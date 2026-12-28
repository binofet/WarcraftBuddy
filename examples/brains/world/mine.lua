-- Mining for whoever learnt it (trades.lua: the lesson and the pick). A vein in sight is gone to, and from there the
-- next places where ore grows, as long as each is near the last. What was mined is smelted at a forge we come by, for
-- nobody can use ore but a miner, and put up at an auction house we come by.
--
-- Herbs for whoever took up Herbalism, by the same code: those in sight only, for where plants grow the next is always
-- near, and a round would never end. But a beginner goes from one to the next until its first rank is full: the first
-- seven were of level 24 to 33 with a skill of 1 to 6, where every plant asks 70 and more (28 Dec: 7 plants in an hour). Nobody makes anything of them here: they go to alchemists and scribes (stuff.lua).
--
--   mine.step(obs)   -- true when it used the tick (gather.lua, out of a fight)
--
-- memory.mine = { tried = { [guid or place] = tick }, kinds = { [entry] = name }, vein, round, held, mined, spent }

local travel = include("travel")
local M = {}

local MINING, HERBS, SICK = 186, 182, 15007
-- The game's own lock data say what opens a thing: a vein is what Mining opens, at the skill it asks (LockType.dbc).
local OPENS = { [3] = MINING, [2] = HERBS }
local SHOWN = { [MINING] = "mining", [HERBS] = "herbs" }
local OUT_OF_SIGHT = 60             -- yards: nearer than this, a vein not seen is gone
local REACH = 4                     -- yards to stand from a vein
local GUARDED, LEAST, MOST = 20, 5, 45     -- yards: what is hostile this near a vein comes for whoever mines it; one yard less for
                                    -- each level it is below us, one more for each above (the server's own rule); with 20
                                    -- for all, pickers of 28 turned back in the starting valleys (28 Dec)
local AGAIN = 2400                  -- ticks: what gave nothing is left alone, as artisan.lua leaves a bare place
local NEXT = 230                    -- yards on foot in the 33 s a camera needs to come (the median of 34, 26 Dec)
local SHOW = 90
local ORE, GEM, METAL, HERB = 7, 3, 7, 9     -- item classes; the subclasses "metal and stone" and "herb"

local function store()
  local s = memory.mine or {}
  memory.mine = s
  s.tried, s.mined, s.held, s.spent = s.tried or {}, s.mined or 0, s.held or {}, s.spent or 0      -- spent: ticks at it
  s.kinds = s.kinds or {}           -- [entry] = name: the veins seen so far
  return s
end

local function show(on, line)
  local s, f = store(), rawget(wb, "show")
  if not on and not s.shown then return end
  s.shown = on or nil
  if f then if on then f(SHOWN[line or MINING], SHOW) else f() end end
end

-- Our skill in Mining and in Herbalism, for what trades.lua says is ours to gather: { [skill line] = value }.
local function skill()
  local want, out = type(memory.trades) == "table" and memory.trades.want or {}, {}
  for line in pairs(SHOWN) do if want[line] then out[line] = 0 end end
  for _, x in ipairs(wb.skills and wb.skills() or {}) do if out[x.id] then out[x.id] = x.value or 0 end end
  return out
end

local asks, line_of = {}, {}        -- [entry] = the skill a vein or a plant asks, false for anything else, and which; asked of the client once
local function vein(entry)
  if entry and asks[entry] == nil then
    local lock = wb.lock and wb.lock(entry)
    if not lock then return false end                      -- the server has not told yet
    asks[entry] = false
    for _, way in ipairs(lock.ways or {}) do if OPENS[way.lock_type] then asks[entry], line_of[entry] = way.skill or 0, OPENS[way.lock_type] end end
  end
  return asks[entry]
end

-- What a beginner can pick, both kinds of each; what each asks its lock says, as of any other. trades.lua goes where they grow.
M.FIRST = { [1617] = "Silverleaf", [3725] = "Silverleaf", [1618] = "Peacebloom", [3724] = "Peacebloom", [1619] = "Earthroot", [3726] = "Earthroot" }
-- May we pick it with the skill we have? nil: the server has not told yet what it asks.
function M.can(entry)
  local need = vein(entry)
  if asks[entry] == nil then return nil end
  local f = need and include("workshop").skill(line_of[entry])
  return f ~= nil and f ~= false and f.value >= need
end
local function novice(value) return value[HERBS] ~= nil and include("workshop").novice(HERBS) end

local function waits(s, obs, key)
  local at = s.tried[key]
  if at and (obs.tick >= at or at - obs.tick > AGAIN) then s.tried[key] = nil return false end
  return at ~= nil
end

-- Ground our own level can stand on, and no enemy at the vein.
local function safe(obs, p)
  if travel.hot(obs, obs.map, p.x, p.y) or include("quest").deadly(obs, p) then return false end
  local _, highest = nil, nil
  if wb.ground_levels then _, highest = wb.ground_levels(obs.map, p.x, p.y, travel.side(obs)) end
  if highest and highest > obs.level then return false end
  for _, u in ipairs(obs.units or {}) do
    if u.hostile and not u.dead then
      local wide = math.min(math.max(GUARDED + ((u.level or 0) > 0 and u.level - obs.level or 0), LEAST), MOST)
      if (u.x - p.x) ^ 2 + (u.y - p.y) ^ 2 < wide ^ 2 then return false end
    end
  end
  return true
end

local function seen(obs, s, value)
  local best
  for _, o in ipairs(obs.objects or {}) do
    local need = o.ready and vein(o.entry)
    local line = need and line_of[o.entry]
    if line == MINING then s.kinds[o.entry] = o.name or "vein" end
    if need and value[line] and value[line] >= need and not waits(s, obs, o.guid) and (not best or o.distance < best.distance) and safe(obs, o) then best = o end
  end
  return best and { guid = best.guid, name = best.name or "vein", map = obs.map, x = best.x, y = best.y, z = best.z, key = best.guid, line = line_of[best.entry] }
end

-- Where a kind we have seen grows next, near enough to the last vein that a camera sees the way and the work.
local function grows(obs, s, value)
  local best, least = nil, NEXT
  local kinds = s.kinds
  if novice(value) then
    kinds = {}
    for entry, name in pairs(value[MINING] and s.kinds or {}) do kinds[entry] = name end
    for entry, name in pairs(M.FIRST) do kinds[entry] = name end
  end
  for entry, name in pairs(kinds) do
    local need = vein(entry)
    for _, p in ipairs(need and (value[line_of[entry]] or -1) >= need and wb.object_spawns and wb.object_spawns(entry, 16) or {}) do
      local d = travel.distance(obs, { map = obs.map, x = p.x, y = p.y })
      local key = string.format("%d:%d:%d", obs.map, math.floor(p.x), math.floor(p.y))
      local bare = s.bare and obs.tick - s.bare.at < AGAIN and obs.tick >= s.bare.at and (s.bare.x - p.x) ^ 2 + (s.bare.y - p.y) ^ 2 < REACH ^ 2
      if d < least and not bare and not waits(s, obs, key) and safe(obs, p) then
        best, least = { name = name, map = obs.map, x = p.x, y = p.y, z = p.z, key = key, place = true, line = line_of[entry] }, d
      end
    end
  end
  return best
end

-- One line for each walk: how far aside it was and what came of it, so that a limit can be set from these.
local function over(obs, s, what)
  local v = s.vein
  s.vein = nil
  s.tried[v.key] = obs.tick + AGAIN
  if v.used then s.bare = { x = v.x, y = v.y, at = obs.tick } end       -- where it stood is where one grows: not looked at again now
  wb.log(string.format("mine: %s%s, %.0f yd off, %.0f s: %s", v.place and "to where it grows: " or "", v.name, v.far, (obs.tick - v.at) / 4, what))
end

local function set_out(obs, s, v)
  v.far, v.at = travel.distance(obs, v), obs.tick
  s.vein = v
end

-- All we hold: obs.items ends at 64 things.
local function bags(obs)
  local all = obs.held or wb.items and wb.items()
  if type(all) ~= "table" then return obs.items or {} end
  obs.held = all
  return all
end
local ores = {}                     -- [entry] = is it: asked of the client once, the noes too
local function ore(entry)
  if ores[entry] == nil then
    local f = wb.item(entry)
    if not (f and f.class) then return false end           -- the server has not told yet
    ores[entry] = f.class == ORE and (f.subclass == METAL or f.subclass == HERB and "herb") or f.class == GEM
  end
  return ores[entry]
end
-- What we mined is not sold to a vendor on the way (errands.junk asks trades.keep) while he would take anything else of
-- ours. Full bags alone are what sends us to him: with those as the reason to let go, 37 bars and the ore of 113 veins
-- went to vendors in an hour, and none to the auction house (26 Dec).
local function other_junk(obs, s)
  local errands, wanted = include("errands"), include("quest").keep(obs)
  for _, i in ipairs(bags(obs)) do
    if not s.held[i.entry] and errands.junk(obs, i, wanted) then return true end
  end
  return false
end
local function ours(entry, value)
  local kind = ore(entry)
  return kind == "herb" and value[HERBS] ~= nil or kind == true and value[MINING] ~= nil
end
local function hold(obs, s)
  local t = memory.trades
  if type(t) ~= "table" then return end
  t.keep = t.keep or {}
  local value = skill()
  for _, i in ipairs(bags(obs)) do
    if not i.worn and not s.held[i.entry] and not t.keep[i.entry] and ours(i.entry, value) then s.held[i.entry] = true end
  end
  if not next(s.held) then return end
  local stays = (obs.free_slots or 0) > 2 or other_junk(obs, s) or nil
  for entry in pairs(s.held) do t.keep[entry] = stays end
end

-- What Mining makes of what we hold, one at a time: { spell, makes }, or nil. Its own recipes say what goes into what.
local FOCUS, WAIT = 8, 24           -- a game object's type (forge, anvil, fire); ticks for one smelting to show in the bags
local function counts(obs)
  local n = {}
  for _, i in ipairs(bags(obs)) do if not i.worn then n[i.entry] = (n[i.entry] or 0) + (i.count or 1) end end
  return n
end
local function to_smelt(have)
  for _, r in ipairs(wb.recipes and wb.recipes() or {}) do
    local enough = r.skill == MINING and r.makes and #(r.reagents or {}) > 0
    for _, g in ipairs(enough and r.reagents or {}) do if (have[g.item] or 0) < g.count then enough = false end end
    if enough then return r end
  end
end

-- At a forge in sight. Which things are forges only their name tells; the server refuses the rest, and those are left.
local function smelt(obs, s)
  local m = s.smelting
  if not m then
    if obs.tick % 4 ~= 0 then return false end
    local forge
    for _, o in ipairs(obs.objects or {}) do
      if o.type == FOCUS and string.find(string.lower(o.name or ""), "forge", 1, true) and not waits(s, obs, o.guid) and
         (not forge or o.distance < forge.distance) and safe(obs, o) then forge = o end
    end
    if not forge or not to_smelt(counts(obs)) then return false end
    m = { key = forge.guid, map = obs.map, x = forge.x, y = forge.y, z = forge.z, n = 0, fails = 0, far = forge.distance }
    s.smelting = m
  end
  local function over(why)
    s.tried[m.key], s.smelting = obs.tick + AGAIN, nil
    wb.log(string.format("mine: smelted %d at a forge %.0f yd off%s", m.n, m.far, why))
    return false
  end
  local how = travel.to(obs, m, REACH)
  if how == "stuck" then return over(": no way there") end
  if how ~= "there" then return true end
  if obs.moving then wb.stop() return true end
  if wb.mounted and wb.mounted() then wb.dismount() return true end
  if include("artisan_work").in_form(obs, s) then return true end
  local have = counts(obs)
  if m.at then
    if (have[m.makes] or 0) > m.had then m.n, m.fails, m.at = m.n + 1, 0, nil
    elseif obs.casting_spell or obs.tick - m.at < WAIT then return true
    else m.fails, m.at = m.fails + 1, nil end
    if m.fails >= 3 then return over(": it would not take it") end
  end
  local r = to_smelt(have)
  if not r then return over("") end
  m.at, m.makes, m.had = obs.tick, r.makes, have[r.makes] or 0
  wb.cast(r.spell)
  return true
end

-- At an auctioneer near by (market.stand); what it fetched, and what nobody bought, comes by post.
local function sell(obs, s)
  if not obs.time or not next(s.held) or include("trades").markets then return false end      -- errands.lua goes there with all we have
  local market, supply = include("market"), include("supply")
  local function go(o, place, within)
    local how = travel.to(o, place, within)
    return how == "planning" and "going" or how
  end
  market.news(obs)
  if supply.collect(obs, nil, go) then return true end
  return market.stand(obs, { keep = include("errands").repair_estimate(obs), food = function() return true end,
                             junk = function() return false end, better = function() return true end }, go)
end

local function work(obs, s)
  local v = s.vein
  if v.used then
    local l = obs.loot
    if l and (l.stage == "opening" or l.stage == "taking") or obs.casting_spell then return true end
    local mine = l and l.id ~= v.loot and l.stage == "done"
    if not mine and obs.tick - v.used < 40 then return true end
    local took = mine and (l.taken or 0) > 0
    local herb = v.line == HERBS
    local n = took and 1 or 0
    if herb then s.picked = (s.picked or 0) + n else s.mined = s.mined + n end
    over(obs, s, took and string.format("%s, %d so far, skill %d, %.0f min at it in all", herb and "picked" or "mined", herb and s.picked or s.mined,
                                        skill()[v.line or MINING] or 0, s.spent / 240) or "nothing came of it")
    s.round = took and (not herb or novice(skill())) and obs.tick or s.round
    return true
  end
  if obs.tick % 4 == 0 and not safe(obs, v) then over(obs, s, "an enemy there") return false end
  if v.place then                                          -- a vein in sight of a growing place goes first
    local o = obs.tick % 4 == 0 and seen(obs, s, skill())
    if o then over(obs, s, "one in sight") set_out(obs, s, o) return true end
  else
    local up = false
    for _, o in ipairs(obs.objects or {}) do if o.guid == v.guid and o.ready then up = true end end
    -- From 80 yd, where it shows, a step aside is enough to lose sight of it: 45 of 170 were called gone, most within two seconds (26 Dec).
    if not up and travel.distance(obs, v) < OUT_OF_SIGHT then over(obs, s, "gone") return true end
  end
  local how = travel.to(obs, v, REACH)
  if how == "stuck" then over(obs, s, "no way there") return false end
  if how ~= "there" then return true end
  if v.place then over(obs, s, "none up") return true end
  if obs.moving then wb.stop() return true end
  if wb.mounted and wb.mounted() then wb.dismount() return true end
  if include("artisan_work").in_form(obs, s) then return true end      -- no cat and no ghost wolf swings a pick
  v.used, v.loot = obs.tick, obs.loot and obs.loot.id
  wb.use_object(v.guid)
  return true
end

-- A trip of its own under way, as company.lua's free(): off a ride, off ground that keeps killing it, gear to mend first.
local function bound()
  local life, quests, errands, mount = memory.life or {}, memory.quest or {}, memory.errands or {}, memory.mount
  return life.ride or life.landed or life.leave or life.leaving or quests.trip or errands.broken or errands.ragged or
         memory.travel and memory.travel.sail or type(mount) == "table" and mount.trip
end

local function fit(obs)
  if obs.dead or obs.ghost or obs.in_combat or #(obs.party or {}) > 0 or include("company").on() or bound() then return false end
  if (obs.health or 0) < 0.5 * (obs.max_health or 1) then return false end
  for _, a in ipairs(obs.auras or {}) do if a.spell == SICK then return false end end
  return true
end

-- The walk to an auctioneer or a mailbox, one line each.
local function errand(obs, s)
  local on = sell(obs, s)
  local e = s.errand
  if on then
    e = e or { at = obs.tick, x = obs.x, y = obs.y, far = 0 }
    e.far = math.max(e.far, travel.distance(obs, e))
    s.errand = e
  elseif e then
    s.errand = nil
    wb.log(string.format("mine: to the auction house or the post: %.0f yd off, %.0f s", e.far, (obs.tick - e.at) / 4))
  end
  return on
end

local step
function M.step(obs)
  local used = step(obs)
  if used then store().spent = store().spent + 1 end
  return used
end
function step(obs)
  local s = store()
  if s.at and (obs.tick < s.at or obs.tick - s.at > 240) then s.vein, s.round, s.errand, s.smelting = nil, nil, nil, nil end     -- a death or a match in between
  if not fit(obs) then
    show(false)
    if not obs.in_combat then s.vein, s.round, s.smelting = nil, nil, nil end
    return false
  end
  s.at = obs.tick
  if s.vein then
    if work(obs, s) then return true end
    s.vein = nil
  end
  if not s.selling and smelt(obs, s) then show(false) return true end
  if s.selling or obs.tick % 4 == 0 then
    hold(obs, s)
    s.selling = errand(obs, s) or nil
    if s.selling then show(false) return true end
  end
  if obs.tick % 4 ~= 0 then return s.round ~= nil and s.shown ~= nil end
  if (obs.free_slots or 0) < 1 or memory.bags_full then s.round = nil show(false) return false end
  local value = skill()
  local v = seen(obs, s, value)
  local first = novice(value)
  if v and (first or v.line ~= HERBS) and not s.round then s.round = obs.tick end
  if not v and first and not s.round and obs.tick % 40 == 0 then     -- a beginner need not see one to begin
    v = grows(obs, s, value)
    if v then s.round = obs.tick end
  end
  v = v or s.round and grows(obs, s, value)
  if not v then s.round = nil show(false) return false end
  set_out(obs, s, v)
  show(true, v.line)
  return true
end

return M
