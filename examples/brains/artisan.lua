-- An artisan's free time (artisan.lua): gathering, crafting and the errands
-- that keep both going. Its shop, orders and parcels are supply.lua's.
--
-- For the owner's companions when he is not playing with them. Their party policy
-- (dungeon/escort.lua) calls it when they are not in his party, and it does
-- nothing until it is switched on:
--
--   local artisan = include("artisan")
--   if artisan.step(obs, foes) then return end   -- true: the tick went to the artisan's work
--   artisan.heard(peer, text)                    -- from on_message: true when it was an order
--   artisan.input(text)                          -- "artisan on" | "artisan off" | "artisan xp <percent>" | "artisan report"
--
-- The switch is kept (wb.keep): on stays on through a restart.
--
-- One tick, first that applies:
--   1. Whatever attacks us, it fights; it pulls nothing.
--   2. A wanted potion we hold the herbs and vials for, it brews (artisan_work.lua).
--   3. An errand in town: room in the bags, a mining pick, the next rank of a
--      profession at its cap, vials.
--   4. A node in sight that we have the skill for, on safe ground, it opens.
--   5. Otherwise it goes where a plant grows that the wanted potions lack; with
--      none in reach, where anything grows that still raises the skill; else
--      anywhere anything grows. No place twice in ten minutes.
--
-- Keeping the level (the companions must not outlevel him): wb.xp() before
-- and after every node gives the experience each kind of node gives. Past the
-- day's allowance (2% of a level by default) a kind that gave
-- any is left alone.
--
-- State is in memory.artisan; what must outlast a restart, under wb.kept().artisan.
local M = {}

local combat = include("combat")
local lost = include("lost_sight")
local work = include("artisan_work")
local protect = include("keep")
local hunt = include("artisan_hunt")
local supply = include("supply")
local enchants = include("enchants")
local fishing = include("fishing")
local dive = include("artisan_dive")
local water = include("water")
-- A policy that remembers deadly ground sets this: function(obs, place) -> true where we do not go to work.
-- The post asks it too (supply.lua).
M.deadly = nil
supply.deadly = function(obs, place) return M.deadly ~= nil and M.deadly(obs, place) or false end
local market = include("market")

local SKILL = { mine = 186, herb = 182 }             -- Mining, Herbalism
-- A node is opened with wb.use_object, as quest objects are. Whether the server
-- takes that for a locked node, or wants the gathering spell cast on it, is
-- for the first live test (Thrall's list, point 2).
local OUT_OF_SIGHT = 60                              -- yards: nearer than this what is not seen is gone; they show from 80 (26 Dec)
local NEAR = 4                                       -- yards to stand from a node to open it
local ROAM = 3000                                    -- yards from where free time began: the farthest it goes (four minutes' ride back)
local FAR = 5000                                     -- the same for the one plant that holds up a potion, for who has nobody waiting
local FAR_TIME = 900                                 -- seconds of free time that must be left to set out that far
local WORTH = 800                                    -- yards a better plant is gone for before a common one nearer by
local SEEN = 60                                      -- yards: a growing place passed this near, with nothing up, is visited
local AGAIN = 2400                                   -- ticks (10 min) before a visited place is tried again
local TRIED = 120                                    -- ticks before a node that gave nothing is tried again
local SAFE = 5                                       -- the ground's creatures at least this many levels below us
local GREY = 100                                     -- a node this far below our skill teaches nothing
local DEEP = 1.5                                     -- yards of water over a node: left alone until we can dive
local DAY = 86400                                    -- seconds

-- Kinds of node by name: what it is and the skill it needs. Name first,
-- because the object's name comes from the server. The entries (a few kinds
-- have a second one in Kalimdor) are only a start for routes: each is used only once wb.object(entry) confirms its name.
local NODES = {
  ["Copper Vein"] = { "mine", 1, 1731, 3763 },          ["Tin Vein"] = { "mine", 65, 1732, 3764 },
  ["Silver Vein"] = { "mine", 75, 1733 },         ["Iron Deposit"] = { "mine", 125, 1735 },
  ["Gold Vein"] = { "mine", 155, 1734 },          ["Mithril Deposit"] = { "mine", 175, 2040 },
  ["Truesilver Deposit"] = { "mine", 230, 2047 }, ["Small Thorium Vein"] = { "mine", 245, 324 },
  ["Rich Thorium Vein"] = { "mine", 275, 175404 },
  ["Peacebloom"] = { "herb", 1, 1618, 3724 },           ["Silverleaf"] = { "herb", 1, 1617, 3725 },
  ["Earthroot"] = { "herb", 15, 1619, 3726 },           ["Mageroyal"] = { "herb", 50, 1620, 3727 },
  ["Stranglekelp"] = { "herb", 85, 2045 },       ["Briarthorn"] = { "herb", 70, 1621, 3729 },          ["Bruiseweed"] = { "herb", 100, 1622, 3730 },
  ["Wild Steelbloom"] = { "herb", 115, 1623 },    ["Grave Moss"] = { "herb", 120, 1628 },
  ["Kingsblood"] = { "herb", 125, 1624 },         ["Liferoot"] = { "herb", 150, 2041 },
  ["Fadeleaf"] = { "herb", 160, 2042 },           ["Goldthorn"] = { "herb", 170, 2046 },
  ["Khadgar's Whisker"] = { "herb", 185, 2043 },  ["Wintersbite"] = { "herb", 195, 2044 },
  ["Firebloom"] = { "herb", 205, 2866 },          ["Purple Lotus"] = { "herb", 210, 142140 },
  ["Arthas' Tears"] = { "herb", 220, 142141 },    ["Sungrass"] = { "herb", 230, 142142 },
  ["Blindweed"] = { "herb", 235, 142143 },        ["Ghost Mushroom"] = { "herb", 245, 142144 },
  ["Gromsblood"] = { "herb", 250, 142145 },       ["Golden Sansam"] = { "herb", 260, 176583 },
  ["Dreamfoil"] = { "herb", 270, 176584 },        ["Mountain Silversage"] = { "herb", 280, 176586 },
  ["Plaguebloom"] = { "herb", 285, 176587 },      ["Icecap"] = { "herb", 290, 176588 },
  ["Black Lotus"] = { "herb", 300, 176589 },
}
M.NODES = NODES

local ALLIANCE = { [1] = true, [3] = true, [4] = true, [7] = true, [11] = true }

local function store()
  local s = memory.artisan
  if not s then
    s = { tried = {}, visited = {}, gain = {}, stat = { nodes = 0, xp = 0, fights = 0 } }
    memory.artisan = s
  end
  if not s.made then                                 -- a fresh start, or a policy from before crafting
    local k = wb.kept and wb.kept()
    k = type(k) == "table" and type(k.artisan) == "table" and k.artisan or {}
    s.made, s.failed, s.later = type(k.made) == "table" and k.made or {}, {}, {}
    if s.on == nil then s.on = k.on and true or nil end
    if s.market == nil then s.market = k.market end       -- false: switched off by hand (resident.lua turns it on otherwise)
    if s.dives == nil then s.dives = k.dives and true or nil end
    if s.leave == nil then s.leave = k.leave and true or nil end
    s.purse, s.allowance = s.purse or tonumber(k.purse), s.allowance or tonumber(k.xp)
  end
  -- memory outlives a reload: whatever an earlier version's store lacks is filled in.
  for _, f in ipairs({ "tried", "visited", "gain", "stat", "made", "failed", "later" }) do s[f] = s[f] or {} end
  for _, f in ipairs({ "nodes", "xp", "fights" }) do s.stat[f] = s.stat[f] or 0 end
  return s
end

-- What outlasts a restart: the switch, and what in the bags is our own make.
local function keep(s)
  s.dirty = nil
  local k = wb.kept and wb.kept()
  if type(k) ~= "table" then k = {} end
  k.artisan = type(k.artisan) == "table" and k.artisan or {}
  k.artisan.on, k.artisan.made, k.artisan.market = s.on and true or nil, s.made, s.market
  k.artisan.purse, k.artisan.xp, k.artisan.dives = s.purse, s.allowance, s.dives and true or nil
  k.artisan.leave = s.leave and true or nil
  if wb.keep then wb.keep(k) end
end

local function apart(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end

local function level_now(obs)
  local have, need = 0, 0
  if wb.xp then have, need = wb.xp() end
  return obs.level + ((need or 0) > 0 and (have or 0) / need or 0)
end

-- Our gathering skills: { mine = value, herb = value } for those we have.
local function skills()
  local out = {}
  for _, s in ipairs(wb.skills and wb.skills() or {}) do
    for kind, id in pairs(SKILL) do if s.id == id then out[kind] = s.value end end
  end
  return out
end

-- Ground we may gather on: every creature there that would attack us at least SAFE levels below.
-- And not ground the policy knows as deadly (M.deadly: where we died twice, were mobbed, or players hold the field).
-- Of sixteen deaths at this work in two hours, seven were on such ground, walked onto again (24 Dec).
local function safe(obs, p)
  if M.deadly and M.deadly(obs, p) then return false end
  if not wb.ground_levels then return true end
  local _, highest = wb.ground_levels(obs.map, p.x, p.y, ALLIANCE[obs.race] and "alliance" or "horde")
  return highest == nil or highest <= obs.level - SAFE
end

-- The day's experience allowance, in levels; and whether a kind may still be gathered.
local function allowed(obs, s, name)
  local gain = s.gain[name]
  if not gain or gain <= 0 then return true end
  local day = math.floor((obs.time or 0) / DAY)
  if s.day ~= day then s.day, s.today = day, 0 end
  return (s.today or 0) + gain <= (s.allowance or 2) / 100
end

-- What the last node gave: from the level before it was opened to now, once the loot is over.
local function settle(obs, s)
  local p = s.pending
  if not p then return end
  local over = obs.loot and obs.loot.stage == "done" or obs.tick - p.tick > 40 or obs.tick < p.tick
  if not over then return end
  -- What the harness and the server made of it, for the first live nodes: one line a node.
  local stage, code = p.sent and "unknown" or "refused", nil
  for _, e in ipairs(obs.errands or {}) do
    if p.id and e.id == p.id then stage, code = e.stage, e.code end
  end
  local loot = obs.loot
  wb.log(string.format("artisan: node %s: errand %s %s%s, loot %s taken=%s left=%s", p.name, tostring(p.id), stage,
    code and (" code " .. code) or "", loot and loot.stage or "none", loot and tostring(loot.taken) or "-", loot and tostring(loot.left) or "-"))
  local took = loot and loot.taken or 0
  if took > 0 then s.stat.picked = (s.stat.picked or 0) + 1 end
  local got = math.max(level_now(obs) - p.level, 0)
  s.gain[p.name] = math.max(s.gain[p.name] or 0, got)
  local day = math.floor((obs.time or 0) / DAY)
  if s.day ~= day then s.day, s.today = day, 0 end
  s.today = (s.today or 0) + got
  s.stat.xp = s.stat.xp + got
  if got > 0 then wb.log(string.format("artisan: %s gave %.4f of a level", p.name, got)) end
  s.pending = nil
end

-- Under water: only for who dives (artisan_dive.lua).
local DIVED = 600                                    -- yards more that a plant to dive for counts: those we can wade to go first
local function sunk(p)
  local depth = wb.water and wb.water(p.x, p.y, p.z)
  return type(depth) == "number" and depth > DEEP
end

-- The node in sight to open: ready, within our skill, allowed, safe, not just tried.
-- The one we set out for is kept while it is there and still ours to open. The
-- nearest in a line is not the nearest by the way: with two about, the way to
-- one led off towards the other, which was then the nearer, and its way led
-- back. (Muggor, 26 Dec 2026 16:10: a route of 212 yd and one of 408 by turns,
-- an about-turn every other tick, 115 in 30 s, and on camera.)
local function node_in_sight(obs, s, have)
  local best, kept
  for _, o in ipairs(obs.objects or {}) do
    local kind = o.name and NODES[o.name]
    local tried = s.tried[o.guid]
    if kind and o.ready and have[kind[1]] and have[kind[1]] >= kind[2] and not (tried and obs.tick < tried)
       and allowed(obs, s, o.name) and safe(obs, o) and not sunk(o) then
      if o.guid == s.node then kept = o end
      if not best or o.distance < best.distance then best = o end
    end
  end
  best = kept or best
  s.node = best and best.guid or nil
  return best
end

-- The nearest place not visited lately where one of the kinds `want` picks grows.
local function nearest(obs, s, have, want, within, roam, fair)
  local best, far = nil, within or math.huge
  for name, kind in pairs(NODES) do
    local value = have[kind[1]]
    if value and value >= kind[2] and want(name, kind, value) and allowed(obs, s, name) then
      for i = 3, #kind do
        local known = wb.object and wb.object(kind[i])
        if known and known.name == name then
          for _, p in ipairs(wb.object_spawns and wb.object_spawns(kind[i], 64) or {}) do
            local deep = sunk(p) and dive.able(obs, s, p)
            local d = apart(obs, p) + (deep and DIVED or 0)
            if d < far and (not s.origin or apart(s.origin, p) <= (roam or ROAM)) then
              local key = string.format("%d:%d:%d", obs.map, math.floor(p.x), math.floor(p.y))
              local seen = s.visited[key]
              if not (seen and obs.tick < seen) and (not fair or fair(p)) and safe(obs, p) and (deep or not sunk(p)) then
                best, far = { x = p.x, y = p.y, z = p.z, map = obs.map, key = key, name = name, deep = deep or nil }, d
              end
            end
          end
        end
      end
    end
  end
  return best
end

-- Whether ground is by an inn of ours. For a far way only; about our own town the creatures' levels do (safe).
-- The nearest Silverleaf to a Horde alchemist in Arathi grows in Loch Modan. wb.services leaves out who is hostile to
-- us, so the other side's inns are not to be asked for: "the nearest inn is theirs" was never true, and Muggor set
-- out for Loch Modan in both its half hours after noon (25 Dec). nil without the harness's word of whose an inn is.
local BY_INN = 1000                                  -- yards
local function home_ground()
  if not (wb.services and rawget(wb, "friendly")) then return nil end
  local inns = {}
  for _, c in ipairs(wb.services(0x10000, 0, 16) or {}) do
    if c.x and c.y and c.faction and wb.friendly(c.faction) then inns[#inns + 1] = c end
  end
  return function(p)
    for _, c in ipairs(inns) do if apart(c, p) <= BY_INN then return true end end
    return false
  end
end

-- Where to gather next: what the potions lack, else what teaches, else anything.
-- What the better potions lack (a plant that asks some skill) goes before the
-- commonest within WORTH yards: 23 of 29 plants picked in an hour were
-- Silverleaf and Peacebloom, which make the least potion (Arlen, 24 Dec).
-- Before all: what a potion lacks that a customer looked for and nobody had (work.asked_for).
-- Then: the one plant that holds up a potion whose other plants we have (work.scarce).
-- Where none of it grows within ROAM, it is gone for as far as FAR while enough of the free time is left, and
-- the work goes on from there, only to ground by an inn of ours: two whose half hours began in Arathi, with 50 and 41 Briarthorn and no Silverleaf
-- within 3,000 yd, brewed nothing in an hour (25 Dec).
-- Whatever stands in sight on the way is picked all the same.
local function next_place(obs, s, have, left)
  local lacking = work.lacking(obs, s)
  local scarce = work.scarce(obs, s)
  local asked, rows = work.asked_for(obs, s)
  local function wished(name) return asked[name] end
  local function held_up(name) return scarce[name] end
  -- With the owner's leave: Superior Mana's plants before all else, as far as FAR (from Westfall the nearest Blindweed
  -- is 3,200 yd off).
  local leave = work.far_plants(obs, s)
  local given = next(leave) and nearest(obs, s, have, function(name) return leave[name] end, nil, FAR)
  if given then return given end
  -- A far way that came to nothing (no way there, a death): the ground is where we stand, not where we meant to be.
  if left and s.origin and apart(obs, s.origin) > ROAM then s.origin = { map = obs.map, x = obs.x, y = obs.y, z = obs.z } end
  -- Who dives goes for what grows under water first. By the way alone it never comes to it: the plants of the least
  -- potion are asked for too, and one of them is always nearer (Gilnus, 26 Dec: an hour switched on, 50 plants, no dive).
  local place = next(asked) and s.dives and nearest(obs, s, have, wished, nil, nil, sunk) or nil
  -- Then the best potion first, where every plant it lacks grows about us. By the way alone it was Silverleaf for the
  -- least potion each time, and three dungeons were lost for want of Greater Mana with its plants 700 yd off (27 Dec).
  for _, row in ipairs(rows or {}) do
    if place then break end
    for name in pairs(row.lacks) do
      local p = nearest(obs, s, have, function(n) return n == name end)
      if not p then place = nil break end
      if not place or apart(obs, p) < apart(obs, place) then place = p end
    end
  end
  place = place or next(asked) and nearest(obs, s, have, wished)
  local far = next(asked) and wished or held_up             -- what was asked for in vain first, near or far
  local home = not place and (next(asked) or next(scarce) and not nearest(obs, s, have, held_up)) and left and left >= FAR_TIME and home_ground()
  if home then
    place = nearest(obs, s, have, far, nil, FAR, home)
    if place then
      wb.log(string.format("artisan: far for %s, %.0f yd, %.0f min left", place.name, apart(obs, place), left / 60))
      s.origin = { map = place.map, x = place.x, y = place.y, z = place.z }
    end
  end
  return place
      or next(scarce) and nearest(obs, s, have, held_up)
      or nearest(obs, s, have, function(name, kind) return kind[2] >= 50 and lacking[name] ~= nil end, WORTH)
      or nearest(obs, s, have, function(name) return lacking[name] ~= nil end)
      or nearest(obs, s, have, function(_, kind, value) return value < kind[2] + GREY end)
      or nearest(obs, s, have, function() return true end)
end

-- One line an hour: what came of it.
local function hourly(obs, s)
  local hour = math.floor((obs.time or 0) / 3600)
  if s.hour == hour then return end
  local first = s.hour == nil
  s.hour = hour
  if first then return end
  local stock = 0
  for _, n in pairs(s.made) do stock = stock + n end
  local st = s.stat
  wb.log(string.format("artisan: hour picked=%d hunted=%d crafted=%d delivered=%d earned=%d own_stock=%d money=%d", st.picked or 0, st.kills or 0,
    st.crafted or 0, st.delivered or 0, st.earned or 0, stock, obs.money or 0))
end

-- The stream's camera is told what comes (wb.show, for a client that has it). It needs up to a minute to be there, so
-- not only of a plant in sight, but of a place a minute off too, if several grow close by it: each is bare more often
-- than not, and of three one is most likely up. Once for each; taken back when nothing was there, in a fight, or when
-- the tick goes to something else (M.guard).
local SHOW, CLOSE_BY = 90, 3
local function show(obs, s, name, key)
  local f, kind = rawget(wb, "show"), NODES[name] and NODES[name][1]
  if not f or not kind or s.shown == key then return end
  s.shown, s.shown_at = key, obs.tick
  f(kind == "mine" and "mining" or "herbs", SHOW)
end
local function hide(s)
  if not s.shown_at then return end
  s.shown_at = nil
  local f = rawget(wb, "show")
  if f then f() end
end
local function grown_likely(place)
  if place.close == nil then
    local n = 0
    for i = 3, #(NODES[place.name] or {}) do
      for _, p in ipairs(wb.object_spawns and wb.object_spawns(NODES[place.name][i], 60) or {}) do
        if apart(place, p) < SEEN then n = n + 1 end
      end
    end
    place.close = n >= CLOSE_BY
  end
  return place.close
end

-- One tick of free time. foes: those engaged with us (from escort.lua's field.engaged). left: seconds of it left,
-- from who has no party to come back to; without it nothing is gone for past ROAM.
-- away: true from a companion's policy when it knows that the owner is not logged in (escort.lua).
function M.step(obs, foes, left, away)
  local s = store()
  if not s.on then return false end
  if obs.dead or obs.ghost then return false end
  -- Where free time began: the first tick after ten minutes not asked (left
  -- the party, switched on, a restart). Gathering stays within ROAM of it, and
  -- M.back walks there when the party wants us again.
  local gap = s.asked and obs.tick - s.asked
  if not gap or gap > 2400 or gap < 0 or not s.origin or s.origin.map ~= obs.map then
    s.origin = { map = obs.map, x = obs.x, y = obs.y, z = obs.z }
  end
  -- A short gap is most often a death on the way: not there again for a while. While a plant is picked or a
  -- potion brewed it may be the cast itself: a resident is not asked during one (class.rest holds still), and
  -- none of 30 plants was counted (24 Dec).
  if gap and (gap > (s.pending and 40 or s.brew and 40 or 8) or gap < 0) then
    if s.place then s.visited[s.place.key] = obs.tick + AGAIN end
    s.place, s.pending, s.job, s.brew = nil, nil, nil, nil
  end
  s.asked, s.grows = obs.tick, NODES
  s.alone = left ~= nil                                -- only who plays for itself is told how long it has (resident.lua)
  s.superior = s.leave and away == true or nil
  settle(obs, s)
  hourly(obs, s)
  if s.dirty and obs.tick % 40 == 0 then keep(s) end
  if obs.tick % 240 == 0 then
    wb.log(string.format("artisan: stat nodes=%d xp=%.4f fights=%d today=%.4f allowance=%.2f%% doing=%s",
      s.stat.nodes, s.stat.xp, s.stat.fights, s.today or 0, s.allowance or 2, s.doing or "none"))
  end
  if dive.air(obs) then s.doing = "up for air" return true end
  -- 1. Whatever is on us: fought, nothing pulled.
  -- One given up for want of sight only when no other is on us, and not from where we stand (lost_sight.lua).
  local on
  for _, f in ipairs(foes or {}) do
    if f.target == obs.guid and (not on or lost.here(obs, on) and not lost.here(obs, f)) then on = f end
  end
  if on then
    if work.away(obs, s) then s.doing = "away" return true end
    if s.doing ~= "fight" then s.stat.fights = s.stat.fights + 1 end
    s.doing = "fight"
    if not lost.step(obs, on) then combat.fight(obs, on) end
    return true
  end
  if s.pending or (obs.loot and (obs.loot.stage == "opening" or obs.loot.stage == "taking")) or obs.casting_spell then
    s.doing = "gathering"
    return true                                   -- Hold still while the node is worked.
  end
  -- In the water after a plant: nothing else before we are out again.
  local function open(node)
    s.tried[node.guid] = obs.tick + TRIED
    local sent, id = wb.use_object(node.guid)
    s.pending = { name = node.name, level = level_now(obs), tick = obs.tick, id = id, sent = sent }
    s.stat.nodes = s.stat.nodes + 1
  end
  if dive.wet(s) then return dive.step(obs, s, function() return "stuck" end, open, function(p) return safe(obs, p) end) end
  -- 2 and 3. Brewing, then errands: these make room, so before the bags are looked at.
  -- An errand begun is ended first: a purchase is told by what the bags gained.
  if s.job and work.town(obs, s) then return true end
  -- Fishing, in its own hour, for who is switched on ("fish on").
  if not s.job and not s.brew and fishing.time(obs) and fishing.step(obs, { left = left, keep = work.floor(), safe = function(p) return safe(obs, p) end }) then
    s.doing = "fishing"
    return true
  end
  -- Then parcels ordered of us, and what was paid.
  supply.shop(obs, s)
  enchants.shop(obs, s)
  local function go(o, place, within) return work.go(o, s, place, within) end
  -- An enchant for ourselves, of another who sells them (enchants.lua): it comes to where we are, so we wait there.
  if not s.brew and not s.job and obs.tick % 40 == 0 then
    enchants.want(obs, { keep = work.floor(), share = 0.2, meet = { map = obs.map, x = obs.x, y = obs.y, z = obs.z } })
  end
  if enchants.waiting(obs) then
    s.doing = "waiting for an enchanter"
    if obs.moving then wb.stop() end
    return true
  end
  if not s.brew and (enchants.meet(obs, s, go) or supply.meet(obs, s, go)
     or supply.deliver(obs, s, go) or s.market and market.stall(obs, s, go)) then return true end
  if work.craft(obs, s, left) then return true end
  if work.town(obs, s) then return true end
  if water.spill(obs) then s.doing = "making room" return true end
  if obs.free_slots <= 2 then
    if s.doing ~= "full" then wb.log("artisan: bags full, gathering ends") end
    s.doing = "full"
    return false
  end
  local have = skills()
  if have.mine and not work.has_pick(obs) then have.mine = nil end
  -- Cloth and hides, for who has a use for them and nothing to pick.
  local function go(o, place, within) return work.go(o, s, place, within) end
  if not next(have) and hunt.step(obs, s, go) then return true end
  if not next(have) then
    if s.doing ~= "unskilled" then wb.log("artisan: no gathering profession") end
    s.doing = "unskilled"
    return false
  end
  -- 4. A node in sight.
  local was = s.node
  local node = node_in_sight(obs, s, have)
  -- The way to it can lead round and out of its sight: gone on to as to a place, or we turn for another and see it again.
  local w = type(s.way) == "table" and s.way or nil
  if w and w.guid == was and not node and w.map == obs.map and obs.tick >= w.seen and obs.tick - w.seen < 8 and apart(obs, w) > OUT_OF_SIGHT then
    s.place = { x = w.x, y = w.y, z = w.z, map = w.map, name = w.name, key = string.format("%d:%d:%d", w.map, math.floor(w.x), math.floor(w.y)) }
  end
  if node then
    s.doing = "to " .. node.name
    show(obs, s, node.name, node.guid)
    if node.distance > NEAR then
      -- The way is asked for once, and again when something else had the body (travel.lua's own two ticks), or when we
      -- stand: not in the three ticks after, in which a longer way is still being worked out.
      if not w or w.guid ~= node.guid or obs.tick < w.seen or obs.tick - w.seen > 2 then w = { guid = node.guid, best = math.huge, best_at = obs.tick } end
      if not w.sent or not obs.moving and obs.tick - w.sent > 3 then
        w.sent = obs.tick
        wb.move_to(node.x, node.y, node.z)
      end
      w.seen, w.map, w.name, w.x, w.y, w.z = obs.tick, obs.map, node.name, node.x, node.y, node.z
      s.way = w
      -- A minute without coming ten yards nearer, in a line or by the way that is left (as travel.lua): no way there. It
      -- is kept while it is in sight, so without this we would stand before it for good.
      local left = obs.moving and obs.tick - w.sent > 12 and (obs.move_remaining or 0) > 0 and obs.move_remaining or math.huge
      if math.min(node.distance, left) < w.best - 10 then w.best, w.best_at = math.min(node.distance, left), obs.tick end
      if obs.tick - w.best_at > 240 then
        wb.log(string.format("artisan: no way to %s, %.0f yd off: left alone", node.name, node.distance))
        s.tried[node.guid], s.node, s.way = obs.tick + AGAIN, nil, nil
      end
      return true
    end
    if obs.moving then wb.stop() end
    if wb.mounted and wb.mounted() then wb.dismount() return true end
    open(node)
    return true
  end
  -- 5. A place where something we want grows. With nothing in sight there, every
  -- growing place about us is as bare: none of them is walked to for ten minutes.
  local place = s.place
  if place and place.map ~= obs.map then place = nil end
  if place and not place.deep and apart(obs, place) < 30 then
    s.visited[place.key] = obs.tick + AGAIN
    for name, kind in pairs(NODES) do
      if have[kind[1]] and have[kind[1]] >= kind[2] then
        for i = 3, #kind do
          for _, p in ipairs(wb.object_spawns and wb.object_spawns(kind[i], 8) or {}) do
            if apart(obs, p) < SEEN then s.visited[string.format("%d:%d:%d", obs.map, math.floor(p.x), math.floor(p.y))] = obs.tick + AGAIN end
          end
        end
      end
    end
    place = nil
    hide(s)                                       -- nothing is up there
  end
  if not place and not (s.looked and obs.tick >= s.looked and obs.tick - s.looked < 8) then
    place = next_place(obs, s, have, left)
    s.looked = not place and obs.tick or nil
  end
  s.place = place
  if place and place.deep then
    if not (s.dive and s.dive.place.key == place.key) and not dive.begin(obs, s, place, function(p) return safe(obs, p) end) then
      s.visited[place.key], s.place = obs.tick + 24 * AGAIN, nil               -- no shore near enough
      return true
    end
    return dive.step(obs, s, go, open, function(p) return safe(obs, p) end)
  end
  if place then
    s.doing = "to where " .. place.name .. " grows"
    if s.shown ~= place.key and apart(obs, place) <= 60 * (wb.mounted and wb.mounted() and 11 or 7) and grown_likely(place) then show(obs, s, place.name, place.key) end
    if work.go(obs, s, place, 20) == "stuck" then
      s.visited[place.key], s.place = obs.tick + 4 * AGAIN, nil
    end
    return true
  end
  if s.looked == obs.tick then s.doing = "nothing near" end
  if s.doing == "nothing near" then return hunt.step(obs, s, go) end
  return true
end

-- Back to where free time began, for the party side to call once invited
-- with the leader out of sight: true while walking, false once there (or with
-- no such place, or another map). The place is forgotten once reached.
function M.back(obs)
  local s = store()
  local o = s.origin
  if not o or o.map ~= obs.map then return false end
  if apart(obs, o) <= 15 then
    if s.back then wb.log(string.format("artisan: back after %.0f yd in %.0f s", s.back.far, (obs.time or 0) - s.back.at)) end
    s.origin, s.back = nil, nil
    return false
  end
  if s.doing ~= "back" or not s.back then
    s.back = { far = apart(obs, o), at = obs.time or 0 }
    wb.log(string.format("artisan: back to where free time began, %.0f yd", s.back.far))
  end
  s.doing, s.place, s.job, s.brew = "back", nil, nil, nil
  -- Ridden when it is far; if the way there is refused, the plain walk.
  if work.go(obs, s, o, 12) == "stuck" and not obs.moving then wb.move_to(o.x, o.y, o.z) end
  return true
end

-- A sale by hand under way: before any other answer to a trade.
-- Whether a drink or a meal would break off what is under way: a plant being picked, a brew.
function M.busy(obs)
  local s = memory.artisan
  return s ~= nil and (s.pending ~= nil or s.brew ~= nil) or fishing.busy(obs) or obs.casting_spell ~= nil or
         obs.loot ~= nil and (obs.loot.stage == "opening" or obs.loot.stage == "taking")
end
M.air = dive.air
-- Every tick, before anything: the fishing pole away and the weapon in hand; a camera called for a plant sent away.
function M.guard(obs)
  fishing.guard(obs)
  local s = memory.artisan
  if type(s) ~= "table" or not s.shown_at then return end
  if obs.tick < s.shown_at or obs.tick - s.shown_at >= SHOW * 4 then s.shown_at = nil return end       -- run out by itself
  if obs.in_combat or obs.dead or not s.asked or obs.tick - s.asked > 40 then hide(s) end
end
function M.hand(obs) return enchants.hand(obs, memory.artisan) or supply.hand(obs, memory.artisan) end
function M.heard(peer, text) return enchants.heard(peer, text) or supply.heard(peer, text) end

-- A resident has no party whose potions it might carry: those it can brew itself, and that are two ranks or more
-- below what it drinks at its level, are its own to sell, whenever they were brewed (Gildan held 34, 24 Dec).
local function own_up(obs, s)
  local held = work.counts(obs)
  for _, r in ipairs(wb.recipes and wb.recipes() or {}) do
    local g = r.makes and supply.GOODS[r.makes]
    if g and not protect.keep(obs, { entry = r.makes }) then
      local better = 0
      for _, o in pairs(supply.GOODS) do if o[1] == g[1] and o[2] > g[2] and o[2] <= obs.level then better = better + 1 end end
      if better >= 2 and (held[r.makes] or 0) > (s.made[r.makes] or 0) and not s.brew then
        s.made[r.makes], s.dirty = held[r.makes], true
      end
    end
  end
end

-- What a trader is not to have while we are switched on, for errands.lua (memory.artisan.keep): herbs, and what
-- goes into the potions we know. Two sold their herbs and vials between two spells of work (24 Dec).
function M.keeps(obs)
  local s = store()
  s.keep = nil
  if not s.on then return end
  local keeps = {}
  local wanted = {}
  for _, w in ipairs(work.WANTED) do wanted[w.spell] = true end
  for _, r in ipairs(wb.recipes and wb.recipes() or {}) do
    if wanted[r.spell] then for _, g in ipairs(r.reagents or {}) do keeps[g.item] = true end end
  end
  for _, i in ipairs(work.holdings(obs)) do
    local f = wb.item and wb.item(i.entry)
    if f and f.class == 7 and f.subclass == 9 then keeps[i.entry] = true end
  end
  s.keep = keeps
  own_up(obs, s)
end

function M.input(text)
  if fishing.input(text) then return true end                         -- "fish on", "fish off", "fish now"
  local market_to = string.match(text, "^artisan market (%a+)$")    -- "artisan market on": lots at the auction house
  if market_to then
    local s = store()
    s.market = market_to == "on"
    keep(s)
    wb.log("artisan: auction house " .. (s.market and "on" or "off"))
    return true
  end
  local s = store()
  local dive_to = string.match(text, "^artisan dive (%a+)$")        -- plants under water (artisan_dive.lua); kept over a restart
  if dive_to then
    s.dives, s.drowned = dive_to == "on" or nil, nil
    keep(s)
    wb.log("artisan: diving " .. (s.dives and "on" or "off"))
    return true
  end
  local leave = string.match(text, "^artisan superior (%a+)$")      -- the owner's leave for one companion: Superior Mana while the owner is away; kept
  if leave then
    s.leave, s.superior = leave == "on" or nil, nil
    keep(s)
    wb.log("artisan: Superior Mana while the owner is away: " .. (s.leave and "on" or "off"))
    return true
  end
  if text == "artisan on" then s.on = true keep(s) wb.log("artisan: on")
  elseif text == "artisan off" then s.on, s.place, s.job = nil, nil, nil keep(s) supply.close() wb.stop() wb.log("artisan: off")
  elseif string.match(text, "^artisan xp ") then
    s.allowance = tonumber(string.match(text, "^artisan xp ([%d%.]+)")) or 0
    keep(s)
    wb.log(string.format("artisan: experience allowance %.2f%% of a level a day", s.allowance))
  elseif string.match(text, "^artisan purse %d+$") then            -- copper never spent on trade; kept over a restart, as the allowance is
    s.purse = tonumber(string.match(text, "%d+"))
    keep(s)
    wb.log(string.format("artisan: %dc stay in the purse", s.purse))
  elseif text == "artisan report" then
    local kinds = {}
    for name, g in pairs(s.gain) do kinds[#kinds + 1] = string.format("%s=%.4f", name, g) end
    table.sort(kinds)
    wb.log(string.format("artisan: on=%s nodes=%d xp=%.4f fights=%d gain %s", tostring(s.on == true), s.stat.nodes, s.stat.xp,
      s.stat.fights, #kinds > 0 and table.concat(kinds, " ") or "none"))
    -- The professions as the server has them (category 11; 9 for cooking, first aid, fishing, riding).
    local skills = {}
    for _, k in ipairs(wb.skills and wb.skills() or {}) do
      if k.category == 11 or k.category == 9 then skills[#skills + 1] = string.format("%s %d/%d", k.name, k.value, k.max) end
    end
    wb.log("artisan: skills " .. (#skills > 0 and table.concat(skills, ", ") or "none"))
  else
    return false
  end
  return true
end

return M
