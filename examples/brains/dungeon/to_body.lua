-- We who raise, in the water, and the body behind a wall of it: to a place in
-- that water with sight of the body, under the wall if need be (dive.lua).
-- (Blackfathom Deeps, dg3h, 2026-12-26 04:44-04:48: Husdan dead four yards
-- from Berbel, Bertok twenty-eight, both level with the healer and behind a
-- wall; the raise refused once, the walk to a body in the water no walk at
-- all, and then the rule for dry ground took the healer sixty-six yards off.
-- By the dungeon's own geometry six yards of swimming gave sight of one.)
local camp = include("dungeon/camp")
local raise = include("raid/raise")
local M = {}

local CAST = 28          -- yards: from here the raise is pressed (raid/raise.lua)
local LOOK = 80          -- yards: bodies farther off are not ours to look for
local AGAIN = 60         -- ticks between two looks for places
local BEGUN = 8          -- ticks for an ordered swim to show as moving
local LONGEST = 960      -- ticks out of a fight without one raised: told to release
local SPELL = { [2] = "Redemption", [5] = "Resurrection", [7] = "Ancestral Spirit" }

local function gap(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2) end

-- The dead of ours near enough, nearest first.
function M.bodies(obs)
  local out = {}
  if obs.dead or obs.ghost or not SPELL[obs.class] or type(obs.z) ~= "number" or not camp.known(SPELL[obs.class]) then return out end
  for _, p in ipairs(obs.party or {}) do
    if p.dead and p.in_view and type(p.x) == "number" and type(p.z) == "number" and gap(obs, p) < LOOK then out[#out + 1] = p end
  end
  table.sort(out, function(a, b) return gap(obs, a) < gap(obs, b) end)
  return out
end

-- Places in the water about the body with sight of it: the nearest to us,
-- then a few of the nearest to it.
local function places(obs, b)
  local water, all = rawget(wb, "water"), {}
  local _, surface = water(obs.x, obs.y, obs.z)
  if type(surface) ~= "number" then return all end
  for _, r in ipairs({ 4, 8, 12, 18, 24 }) do for k = 0, 7 do for _, down in ipairs({ 1.2, 4, 8, 12 }) do
    local p = { x = b.x + r * math.cos(k * math.pi / 4), y = b.y + r * math.sin(k * math.pi / 4), z = surface - down }
    if gap(p, b) < CAST - 2 and type(water(p.x, p.y, p.z)) == "number" and wb.sight(p.x, p.y, p.z, b.x, b.y, b.z) == true then all[#all + 1] = p end
  end end end
  table.sort(all, function(a, c) return gap(a, obs) < gap(c, obs) end)
  local out = {}
  for i = 1, math.min(8, #all) do out[i] = table.remove(all, 1) end
  table.sort(all, function(a, c) return gap(a, b) < gap(c, b) end)
  for i = 1, math.min(4, #all) do out[#out + 1] = all[i] end
  return out
end

-- We are in the water with one of ours to raise, not yet told to release: that
-- comes before the swim to the leader. (Guxdan's five, Blackfathom Deeps,
-- 2026-12-26 11:30:53 to 11:33:22: the healer eight times by the body, five
-- yards off and in sight of it, and each time off again to the leader forty
-- yards behind the wall; no raise pressed, and the body told to release.)
function M.first(obs)
  if not rawget(wb, "swimming") or not wb.swimming() then return false end
  local t = memory.to_body
  local told = type(t) == "table" and type(t.told) == "table" and t.told or {}
  for _, b in ipairs(M.bodies(obs)) do
    if not told[b.guid] and not raise.refused(b.guid) then return true end
  end
  return false
end

-- True while we swim there. False: the raise's own turn, or nothing to do.
function M.step(obs, say)
  if obs.in_combat or obs.casting_spell or not rawget(wb, "water") or not rawget(wb, "sight") or not rawget(wb, "swim_to") or
     not rawget(wb, "swimming") or not wb.swimming() then return false end
  local dead = M.bodies(obs)
  if #dead == 0 then memory.to_body = nil return false end
  local t = memory.to_body
  if type(t) ~= "table" or type(t.since) ~= "number" or type(t.told) ~= "table" or obs.tick < t.since or obs.tick - (type(t.seen) == "number" and t.seen or 0) > 240 then
    t = { since = obs.tick, told = {} }
    memory.to_body = t
  end
  t.seen = obs.tick
  for _, b in ipairs(dead) do
    if gap(obs, b) <= CAST and wb.sight(b.guid) == true and not raise.refused(b.guid) then
      if type(memory.hidden) == "table" then memory.hidden[b.guid] = nil end   -- in sight now: pressed from here, not walked onto
      if type(t.to) == "table" then
        t.to = nil
        if obs.moving then wb.stop() end
      end
      return false
    end
  end
  if obs.tick - t.since >= LONGEST then
    for _, b in ipairs(dead) do
      if not t.told[b.guid] and type(b.name) == "string" then
        t.told[b.guid] = true
        wb.tell(string.lower(b.name), "release")
        say(obs, string.format("no place with sight of %s's body reached in four minutes, %.0f yards off: told to release", b.name, gap(obs, b)))
      end
    end
    return false
  end
  -- Ordered a moment ago and not yet moving is under way too. And a place
  -- set out for in vain is not chosen again, with a line to say how it ended.
  -- (dg4h, 2026-12-26 05:14:52 to 05:18:52: "to where Bonzin's body is in
  -- sight: 28 yards", sixteen times from the same place, nothing between.)
  if type(t.to) == "table" and (obs.moving or type(t.look) == "number" and obs.tick >= t.look and obs.tick - t.look < BEGUN) then return true end
  if type(t.look) == "number" and obs.tick >= t.look and obs.tick - t.look < AGAIN then return false end
  if type(t.vain) ~= "table" then t.vain = {} end
  if type(t.to) == "table" and type(t.to.x) == "number" then
    t.vain[#t.vain + 1] = { x = t.to.x, y = t.to.y, z = t.to.z }
    say(obs, string.format("no raise from %.0f %.0f %.0f: %.0f yards from it now, the body %.0f off, sight %s: another place", t.to.x, t.to.y, t.to.z,
                           gap(obs, t.to), gap(obs, dead[1]), tostring(wb.sight(dead[1].guid))))
  end
  t.look, t.to = obs.tick, nil
  for _, b in ipairs(dead) do
    local spots = {}
    for _, p in ipairs(places(obs, b)) do
      local vain = false
      for _, v in ipairs(t.vain) do vain = vain or gap(p, v) < 3 end
      if not vain then spots[#spots + 1] = p end
    end
    for i, p in ipairs(spots) do
      if wb.swim_to(p.x, p.y, p.z) then
        t.to = p
        say(obs, string.format("to where %s's body is in sight: %.0f %.0f %.0f, %.0f yards", b.name or "a", p.x, p.y, p.z, gap(obs, p)))
        return true
      end
    end
    if spots[1] then
      local first = table.remove(spots, 1)
      if include("dive").start(obs, first, spots, say) then return true end
    end
  end
  return false
end

return M
