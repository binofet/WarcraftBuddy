-- A soulstone in a raid: a warlock lays it on one healer between two fights,
-- and after a wipe that healer gets up by itself and raises the others:
-- nobody has to run back. The press is the class's (class.lay_stone).
--
-- On whom: a priest, in their order, while one lives; else any healer.
-- By whom: the warlocks in the order of the roster; one who cannot says why
-- and the next is named. Nobody waits for it. It lies fifteen minutes (900 s, Spell.dbc;
-- 894.6 left just after a laying, 26 Dec). One that would run out in the coming boss fight is laid anew, by
-- another warlock, whose own is ready (class.lay_stone, `needs`): ours was gone at the first Firemaw pull (27 Dec).
-- Getting up (a shaman's ankh too): only after a lost fight or when told to
-- release, and with nothing hostile near enough to notice us.
--
--   stone.lead(obs, s)          the leader's, between fights
--   stone.pulled(obs, boss, s)  the leader's, in a boss fight: once each, the seconds the stone has left
--   stone.heard(words, tick)    the order, at the warlock
--   stone.no(name, words, tick) a warlock's no, at the leader
--   stone.run(obs, tell)        the warlock's: true while it is at it
--   stone.up(obs, phase, told)  the dead: true when it gets up now, or waits for the room to
local M = {}
local class = include("class")
local allies = include("raid/allies")
local LAID = { [20707] = true, [20762] = true, [20763] = true, [20764] = true, [20765] = true, [27239] = true, [47883] = true }      -- the stones' auras (item_template)
local HEARD = 40          -- ticks an order holds: the ten seconds raid.lua gives any word (FRESH)
local REST = 3600         -- ticks: a stone's own fifteen minutes (item_template); a no without a time is asked again after as long
local NEEDS = 306         -- seconds it must still last: our longest won boss fight, Broodlord Lashlayer, 25 Dec 20:05:37 to 20:10:43
local NOTICED = 45        -- yards: the farthest a creature notices anyone from (GetAttackDistance: twenty, and one a level, 25 at most)

local function able() return type(class) == "table" and class.lay_stone and rawget(wb, "self_raise") and rawget(wb, "raise_self") end
local function carries(guid)      -- and for how many seconds more, where the client knows
  for _, a in ipairs(wb.auras(guid) or {}) do if LAID[a.spell] then return true, a.remaining end end
  return false
end

-- s: on (inside, begun, a boss still ahead, no fight), healers and warlocks (names in order),
-- alive(name): its guid when it is here and up, tell(name, text), log(text)
function M.lead(obs, s)
  if not s.on or obs.tick % 4 ~= 0 or not able() then return end
  local r = memory.stone
  if type(r) ~= "table" then r = { no = {} } memory.stone = r end
  local whom, guid
  for _, name in ipairs(s.healers) do
    guid = s.alive(name)
    if guid then whom = name break end
  end
  if not whom then return end
  local on, left = carries(guid)
  if on and not (left and left < NEEDS) then
    if r.told ~= "on " .. whom then r.told = "on " .. whom s.log("STONE lies on " .. whom) end
    return
  end
  for _, name in ipairs(s.warlocks) do
    local till = r.no[name]
    if till and (obs.tick >= till or till - obs.tick > REST) then till = nil end
    if not till and s.alive(name) then
      if r.told ~= name .. whom then
        r.told = name .. whom
        s.log(string.format("STONE order: %s lays one on %s%s", name, whom, on and string.format(", whose last has %.0f s", left) or ""))
      end
      return s.tell(name, string.format("rq %s %s %d", guid, whom, NEEDS))
    end
  end
  if r.told ~= "none" then r.told = "none" s.log("STONE no warlock can lay one just now") end
end

-- It may run out in the middle of the fight: how often is what this line is for.
function M.pulled(obs, boss, s)
  if memory.stone_pull == boss.guid or not able() then return end
  memory.stone_pull = boss.guid
  local list = {}
  for _, name in ipairs(s.healers) do
    local guid = s.alive(name)
    local on, left = false, nil
    if guid then on, left = carries(guid) end
    if on and not list[name] then
      list[name] = true
      list[#list + 1] = string.format("%s %s", name, left and string.format("%.0f s", left) or "?")
    end
  end
  s.log(string.format("STONE at the pull of %s: %s", boss.name or tostring(boss.entry), #list > 0 and table.concat(list, ", ") or "none"))
end

function M.no(name, w, tick)
  local r = memory.stone
  if type(r) ~= "table" then return end
  local left = tonumber(w[3])
  r.no[name] = tick + math.min(REST, left and math.ceil(left * 4) or REST)
  wb.log(string.format("STONE %s cannot: %s%s", name, tostring(w[2]), left and string.format(", %d s", left) or ""))
end

function M.heard(w, tick)
  if w[2] and w[3] then memory.stone_order = { guid = w[2], name = w[3], needs = tonumber(w[4]), tick = tick } end
end

local FINAL = { cooldown = true, unknown = true, ["no shard"] = true, ["no room"] = true }
function M.run(obs, tell)
  local o = memory.stone_order
  if type(o) ~= "table" or not able() then return false end
  if obs.tick < o.tick or obs.tick - o.tick >= HEARD or obs.dead or obs.ghost or obs.in_combat then memory.stone_order = nil return false end
  -- In reach first: no stone is made, and no walk broken off, for one far away.
  local one = allies.find(obs, o.guid)
  if not one or not one.distance or one.distance > 29 then return false end
  local ok, why, left = class.lay_stone(obs, o.guid, o.needs)
  if ok then return true end
  if FINAL[why] then
    memory.stone_order = nil
    tell(string.format("rq %s%s", (string.gsub(why, "%s", "_")), why == "cooldown" and left and string.format(" %.0f", left) or ""))
  end
  return false
end

function M.up(obs, phase, told)
  if obs.ghost or not rawget(wb, "self_raise") or not rawget(wb, "raise_self") then return false end
  if not (told or phase == "lost" or phase == "wipe") then return false end
  local spell = wb.self_raise()
  if not spell or spell == 0 then return false end
  for _, u in ipairs(obs.units or {}) do
    -- As far as this one notices one of our level (the same function: twenty, one more or less a level).
    -- Four Technicians of level 60 stood 29 yards from the only stone, forty dead (27 Dec 02:56:31).
    local far = u.level and u.level > 0 and obs.level and math.max(5, math.min(NOTICED, 20 + u.level - obs.level)) or NOTICED
    if u.in_combat or math.floor((u.unit_flags or 0) / 0x80000) % 2 == 1 then far = NOTICED end      -- after somebody yet: gone home first
    if u.hostile and not u.dead and (u.distance or 0) <= far then
      if memory.stone_wait ~= u.guid then
        memory.stone_wait = u.guid
        wb.log(string.format("STONE not yet: %s stands %.0f yards from my body", u.name or tostring(u.entry), u.distance or 0))
      end
      return false      -- told to release, it does: better a walk than lying here for good
    end
  end
  local died = type(memory.died) == "table" and memory.died.tick or 0
  local at = memory.stone_up
  if type(at) ~= "table" or at.died ~= died then at = nil end
  if at and told and obs.tick - at.tick >= 8 then return false end      -- tried and still down: released, not tried for ever
  if not at or obs.tick - at.tick >= 8 then      -- the two seconds between two releases (raid.lua)
    memory.stone_up = { tick = obs.tick, died = died }
    wb.log(string.format("STONE I get up by myself (%s)", tostring(spell)))
    wb.raise_self()
  end
  return true
end

return M
