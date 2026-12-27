-- The healer out of reach of those who kick casts. (Uther, Stratholme,
-- 2026-12-27: eight Pummels of Skeletal Berserkers, eight heals broken, and all
-- three deaths of the tank with them.) By 193 of our own recordings: 444 kicks, 441 at one who
-- cast within reach, 358 casts broken; in most the kicker was fighting another,
-- 4.5 yards from ours. After a broken heal somebody died within fifteen
-- seconds in 14 of 117 cases, after any other broken cast in 4 of 241; and one
-- cast is broken in 132 seconds of standing there. So it is for the healer
-- alone: for the others the walk costs what it saves.
--
-- Who kicks is known by what our own fights showed: breakers_seen.lua from the
-- recordings, and in play a kick that landed on one of us, kept by its kind.
-- That a spell is a kick, and how far it goes, is in the game's own data.
local field = include("field")
local M = {}
local KICK = 68      -- the effect: interrupts a cast
local ARM = 5        -- yards: the range the game's data give Shield Bash, Kick and Pummel, the kicks our recordings show; one cast from farther (Earth Shock, 20) would send the healer too far
local BODY = 1.5     -- a player's own reach, and a man-sized creature's where the client does not say

local function shape(k) return type(k) == "table" and type(k.of) == "table" end
local function kinds()
  if not shape(memory.breakers) then
    local of, all = {}, rawget(wb, "kept") and wb.kept()
    for entry, spells in pairs(include("breakers_seen")) do
      for _, s in ipairs(spells) do if not of[entry] and M.kick(s) then of[entry] = s end end
    end
    for entry, s in pairs(type(all) == "table" and type(all.breakers) == "table" and all.breakers or {}) do
      if tonumber(entry) and type(s) == "number" then of[tonumber(entry)] = of[tonumber(entry)] or s end
    end
    memory.breakers = { of = of }
  end
  return memory.breakers
end

-- Is this spell a kick struck by hand?
function M.kick(spell)
  local f = wb.spell(spell)
  if type(f) ~= "table" or type(f.effects) ~= "table" or type(f.range) ~= "number" or f.range <= 0 or f.range > ARM then return false end
  for i = 1, 3 do if f.effects[i] == KICK then return true end end
  return false
end

-- How far from one of this kind a cast is safe, or nil.
function M.reach(unit)
  local s = unit.entry and kinds().of[unit.entry]
  if not s then return nil end
  return ARM + (type(unit.reach) == "number" and unit.reach > 0 and unit.reach or BODY) + BODY
end

-- Every look of a fight, any of us: kicks that landed on one of ours.
function M.learn(obs, foes, say)
  local k = kinds()
  local last = type(k.time) == "number" and k.time < obs.time and k.time or nil
  k.time = obs.time
  if not last or obs.time - last > 2 or not rawget(wb, "blows") then return end
  local list = wb.blows(obs.time - last)
  for _, b in ipairs(type(list) == "table" and list or {}) do
    if b.kind == "spell" and b.landed ~= false and type(b.spell) == "number" then
      local by
      for _, u in ipairs(foes) do if u.guid == b.by then by = u end end
      local ours = b.to == obs.guid
      for _, m in ipairs(obs.party or {}) do ours = ours or m.guid == b.to end
      if by and by.entry and ours and M.kick(b.spell) then
        if b.to == obs.guid then k.struck, k.by = obs.time, b.spell end
        if not k.of[by.entry] then
          k.of[by.entry] = b.spell
          local f = wb.spell(b.spell)
          say(obs, string.format("learned: %s breaks casts by hand (%s)", by.name or by.entry, f and f.name or b.spell))
          local all = rawget(wb, "kept") and wb.kept()
          if rawget(wb, "keep") then
            all = type(all) == "table" and all or {}
            if type(all.breakers) ~= "table" then all.breakers = {} end
            all.breakers[tostring(by.entry)] = b.spell
            wb.keep(all)
          end
        end
      end
    end
  end
end

-- Our own heal was just broken: its school is shut as long as the kick's own
-- data say, and the way out costs nothing.
function M.shut(obs)
  local k = kinds()
  if type(k.struck) ~= "number" or obs.time < k.struck then return false end
  local p = (obs.presses or {})[1]      -- the last: once another went off since, nothing is shut that we need
  local f = p and (p.interrupted or p.reason == 40) and wb.spell(k.by)
  return type(f) == "table" and type(f.duration) == "number" and obs.time - k.struck < f.duration
end

-- True while the healer walks out. Nothing of it with one of them on us: then
-- it comes along, and the tank is to have it.
function M.out(obs, foes, lead, go, say)
  local rows = {}
  for _, u in ipairs(foes) do
    local r = not u.dead and M.reach(u)
    if r then
      if u.targeting_me then return false end
      rows[u.entry] = math.max(rows[u.entry] or 0, r)
    end
  end
  if next(rows) == nil or obs.casting_spell then return false end
  return include("aloof").step(obs, { keep_off = rows }, foes, lead, go, say, "kick_off", "breaks casts") == "go"
end

return M
