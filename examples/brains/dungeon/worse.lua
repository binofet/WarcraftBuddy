-- What the tank keeps for the worst is kept until the worst has come.
-- (Archaedas, Uldaman, the Alliance five's own log: the healer dry and Shield
-- Wall pressed 2026-12-26 19:26:24, 2026-12-27 00:37:22 and 02:58:34; the two
-- Vault Warders joined 41 and 17 seconds after the last two, and the tank was
-- dead some 40 seconds after that. By the healer's recording the Warders dealt
-- 103 a second to the five, Archaedas 25.)
-- So each death of the tank at a boss teaches which kind that came later dealt
-- more than the boss. At that boss again, until one of that kind has struck one
-- of us, a dry healer is no reason to press. Kept by boss, across restarts.
-- His own rules for his last health (warrior.lua, haul.lua) stay as they are.
local M = {}

local function boss_of(stops, units)
  for _, u in ipairs(units or {}) do
    for _, s in ipairs(stops or {}) do if u.entry and s.boss == u.entry then return u end end
  end
  return nil
end

local function kept()
  local k = wb.kept and wb.kept()
  return type(k) == "table" and k or {}
end

-- The tank is dead: `units` as they stand over him.
function M.learn(units, stops, say)
  if not (wb.keep and wb.kept) then return end
  local boss = boss_of(stops, units)
  if not boss then return end
  local later = include("came_later")
  local _, his = later.deals(boss.guid, true)
  local sum, name, most = {}, {}, nil
  for _, u in ipairs(units) do
    local late, rate = later.deals(u.guid, true)
    if late and rate and u.entry and u.entry ~= boss.entry and not u.dead then
      sum[u.entry], name[u.entry] = (sum[u.entry] or 0) + rate, u.name
      if not most or sum[u.entry] > sum[most] then most = u.entry end
    end
  end
  if not most or sum[most] <= (his or 0) then return end
  local k = kept()
  local w = type(k.worse) == "table" and k.worse or {}
  say(string.format("worse than %s: %s, came later and dealt %.0f a second, he %.0f", boss.name or boss.entry, name[most] or most, sum[most], his or 0))
  if w[tostring(boss.entry)] == most then return end
  w[tostring(boss.entry)] = most
  k.worse = w
  wb.keep(k)
end

-- This fight's book: which kinds have struck one of us. One that came, struck and
-- fell before the healer was dry has come too (Bolvar, reading this file).
local function book()
  local s = memory.worse
  if type(s) ~= "table" or s.fight ~= memory.fighting or type(s.struck) ~= "table" then
    s = { fight = memory.fighting, struck = {} }
    memory.worse = s
  end
  return s
end

-- Every tick of the fight: true once, when what we waited for has struck.
function M.now(foes)
  local s = book()
  for _, u in ipairs(foes) do
    if u.entry and not s.struck[u.entry] then
      local _, rate = include("came_later").deals(u.guid)
      if rate then s.struck[u.entry] = true end
    end
  end
  if not s.held or not s.struck[s.held] then return false end
  s.held = nil
  return true
end

-- Asked with the healer dry, after M.now: true while what killed the tank here
-- before has not struck yet.
function M.wait(foes, stops, say)
  local s = book()
  local boss = boss_of(stops, foes)
  local w = boss and kept().worse
  local kind = type(w) == "table" and w[tostring(boss.entry)]
  if type(kind) ~= "number" or s.struck[kind] then return false end
  if not s.held then say("the healer is dry: what is kept waits for what killed the tank here before (" .. kind .. ")") end
  s.held = kind
  return true
end

return M
