-- Rebirth in a raid: a druid raises one of the dead in the middle of a boss
-- fight. The leader names one druid and one body, once a second; the druid
-- does it (class.raise_in_fight: the press, the seed, the form). Ten minutes
-- of cooldown and a seed each, so: against a boss only, and one body by one.
--
-- Whom: a dead tank, then a dead healer, in the order of the roster; a healer
-- first when no healer lives but the one who would do it. Nobody else.
-- Who: a druid who heals and says it could, the nearest to the body. Not a
-- tank: it would leave its form. Where the body lies does not matter: who is
-- raised gets up beside the druid (setResurrectRequestData, AzerothCore).
--
--   rebirth.word(obs)            a druid healer's word on itself, for its hello: "yes", or why not
--   rebirth.lead(obs, s)         the leader's: whom, by whom; s in raid.lua
--   rebirth.heard(words, tick)   the order, at the druid
--   rebirth.run(obs, s)          the druid's: true while it is at it, and nothing else then
local M = {}
local class = include("class")
local allies = include("raid/allies")
local HEARD = 40      -- ticks an order holds: the ten seconds raid.lua gives any word (FRESH)

function M.word(obs)
  if type(class) ~= "table" or not class.raise_in_fight or obs.dead or obs.ghost then return "no" end
  if memory.rebirth_barred then return "barred:" .. memory.rebirth_barred end
  local ok, why = class.raise_in_fight(obs)
  return ok and "yes" or (string.gsub(tostring(why or "no"), "%s", "_"))
end

-- s: boss (a boss is being fought), people (a list, in the order of the roster: name, role, guid,
-- x, y, z, dead, ghost, word), tell(name, text), log(text)
function M.lead(obs, s)
  if not s.boss then
    memory.rebirth = nil
    return
  end
  local r = memory.rebirth
  if type(r) ~= "table" then r = { given = {}, no = {}, up = {} } memory.rebirth = r end
  if obs.tick % 4 ~= 0 then return end
  local by, druids, healers = {}, {}, 0
  for _, p in ipairs(s.people) do
    by[p.name] = p
    if not p.dead and not p.ghost then
      if p.role == "healer" then healers = healers + 1 end
      if p.word == "yes" then druids[#druids + 1] = p end
      local barred = p.word and string.match(p.word, "^barred:(.+)$")
      if barred then r.no[p.name .. barred] = true end
      if r.given[p.name] then
        s.log(string.format("REBIRTH %s is up again, %.0f s after the cast", p.name, (obs.tick - r.given[p.name]) / 4))
        r.given[p.name], r.up[p.name] = nil, obs.tick
      end
    elseif r.up[p.name] then
      s.log(string.format("REBIRTH %s is dead again after %.0f s", p.name, (obs.tick - r.up[p.name]) / 4))
      r.up[p.name] = nil
    end
  end
  -- The order that stands: done when its druid's cooldown has begun, over when either is not what it was.
  local o = r.order
  if o then
    local d, b = by[o.druid], by[o.name]
    if d and d.word == "cooldown" then
      s.log(string.format("REBIRTH cast by %s on %s, %.0f s after the order", o.druid, o.name, (obs.tick - o.tick) / 4))
      if b and b.dead then r.given[o.name] = obs.tick end
      r.order = nil
    elseif not d or d.dead or d.ghost or d.word ~= "yes" or not b or not b.dead or b.ghost then
      s.log(string.format("REBIRTH given up: %s for %s, %s", o.druid, o.name,
        not d and "not heard from" or (d.dead or d.ghost) and "dead" or d.word ~= "yes" and tostring(d.word) or "the body is up or gone"))
      r.order = nil
    else
      return s.tell(o.druid, string.format("rz %s %s %.1f %.1f %.1f", b.guid, o.name, b.x, b.y, b.z))
    end
    return
  end
  if #druids == 0 then return end
  local order = healers <= 1 and { "healer", "tank" } or { "tank", "healer" }
  for _, role in ipairs(order) do
    for _, b in ipairs(s.people) do
      if b.role == role and b.dead and not b.ghost and b.guid and not r.given[b.name] then
        local one, far
        for _, d in ipairs(druids) do
          local away = math.sqrt((d.x - b.x) ^ 2 + (d.y - b.y) ^ 2)
          if not r.no[d.name .. b.guid] and (not far or away < far) then one, far = d, away end
        end
        if one then
          r.order = { druid = one.name, name = b.name, tick = obs.tick }
          s.log(string.format("REBIRTH order: %s raises %s (%s), %.0f yards; %d healers alive", one.name, b.name, role, far, healers))
          return s.tell(one.name, string.format("rz %s %s %.1f %.1f %.1f", b.guid, b.name, b.x, b.y, b.z))
        end
      end
    end
  end
end

function M.heard(w, tick)
  local x, y, z = tonumber(w[4]), tonumber(w[5]), tonumber(w[6])
  if not (w[2] and w[3] and x and y and z) then return end
  local o = memory.rebirth_order
  if type(o) ~= "table" or o.guid ~= w[2] or tick < o.tick or tick - o.tick >= HEARD then o = { guid = w[2], since = tick } memory.rebirth_order = o end
  o.name, o.x, o.y, o.z, o.tick = w[3], x, y, z, tick
end

-- s: go(point), stand(), log(text), bars(body): true where the way to it is closed (lava)
function M.run(obs, s)
  local o = memory.rebirth_order
  if type(o) ~= "table" then memory.rebirth_barred = nil return false end
  if obs.tick < o.tick or obs.tick - o.tick >= HEARD or obs.dead or obs.ghost then
    memory.rebirth_order, memory.rebirth_barred = nil, nil
    return false
  end
  if memory.rebirth_barred or not class.raise_in_fight then return false end
  local body = allies.find(obs, o.guid)
  -- Near enough while still walking: stand first, a cast begun on the move breaks.
  if obs.moving and body and body.distance and body.distance < 28 and o.why ~= "unseen" then s.stand() return true end
  local ok, why, far = class.raise_in_fight(obs, o.guid)
  if why ~= o.why then
    o.why = why
    if why and why ~= "busy" then s.log(string.format("REBIRTH on %s: %s%s", o.name, why, far and string.format(", %.0f yards", far) or "")) end
  end
  if ok then return true end
  if why == "busy" then
    -- Our own cast runs out first, and no other is begun. With none running it is the global cooldown or a refused press
    -- put aside for a while: then it heals on, and asks again each tick before anything else. One druid's was refused and
    -- it stood from roar to roar without a cast, 27 seconds the longest, two tanks dead (Nefarian, 31 Dec 09:36 to 09:41).
    if not obs.casting_spell then
      if not o.aside then
        o.aside = true
        s.log(string.format("REBIRTH on %s: not at this moment, I heal on", o.name))
      end
      return false
    end
    if obs.moving then s.stand() end
    return true
  end
  if why == "far" or why == "unseen" or why == "no body" and (not body or body.dead) then
    o.distance = math.sqrt((o.x - obs.x) ^ 2 + (o.y - obs.y) ^ 2 + (o.z - obs.z) ^ 2)
    if s.bars and s.bars(o) then
      memory.rebirth_barred = o.guid
      s.log("REBIRTH no way to the body of " .. o.name)
      return false
    end
    s.go({ x = o.x, y = o.y, z = o.z })
    return true
  end
  return false      -- held, or it cannot any more: the leader hears that in our hello
end

return M
