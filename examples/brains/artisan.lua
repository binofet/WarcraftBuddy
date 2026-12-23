-- An artisan's free time (artisan.lua): gathering for now. Later, crafting
-- and trade. See tirion-artisan-design.md.
--
-- For Joel's companions when he is not playing with them. Their party policy
-- (dungeon/escort.lua) calls it when they are not in his party, and it does
-- nothing until it is switched on:
--
--   local artisan = include("artisan")
--   if artisan.step(obs, foes) then return end   -- true: the tick went to gathering
--   artisan.input(text)                          -- "artisan on" | "artisan off" | "artisan xp <percent>" | "artisan report"
--
-- The switch is in memory: off after every restart.
--
-- A gather stretch has these steps:
--   1. Whatever attacks us, it fights; it pulls nothing.
--   2. A node in sight that we have the skill for, on safe ground, it opens.
--   3. Otherwise it walks to the nearest known place where such a node grows
--      that it has not visited for 10 minutes, if that place is within 600 yd.
--   4. Bags nearly full: the stretch ends and it stands by.
--
-- Keeping the level (Joel's companions must not outlevel him): wb.xp() before
-- and after every node gives the experience each kind of node gives. Past the
-- day's allowance (0 by default) a kind that gave any is left alone.
--
-- State is in memory.artisan.
local M = {}

local combat = include("combat")

local SKILL = { mine = 186, herb = 182 }             -- Mining, Herbalism
-- A node is opened with wb.use_object, as quest objects are. Whether the server
-- takes that for a locked node, or wants the gathering spell cast on it, is
-- for the first live test (Thrall's list, point 2).
local NEAR = 4                                       -- yards to stand from a node to open it
local ROAM = 600                                     -- yards from where free time began: the farthest it goes
local AGAIN = 2400                                   -- ticks (10 min) before a visited place is tried again
local TRIED = 120                                    -- ticks before a node that gave nothing is tried again
local SAFE = 5                                       -- the ground's creatures at least this many levels below us
local DAY = 86400                                    -- seconds

-- Kinds of node by name: what it is and the skill it needs. Name first,
-- because the object's name comes from the server. The entries are only a
-- start for routes: each is used only once wb.object(entry) confirms its name.
local NODES = {
  ["Copper Vein"] = { "mine", 1, 1731 },          ["Tin Vein"] = { "mine", 65, 1732 },
  ["Silver Vein"] = { "mine", 75, 1733 },         ["Iron Deposit"] = { "mine", 125, 1735 },
  ["Gold Vein"] = { "mine", 155, 1734 },          ["Mithril Deposit"] = { "mine", 175, 2040 },
  ["Truesilver Deposit"] = { "mine", 230, 2047 }, ["Small Thorium Vein"] = { "mine", 245, 324 },
  ["Rich Thorium Vein"] = { "mine", 275, 175404 },
  ["Peacebloom"] = { "herb", 1, 1618 },           ["Silverleaf"] = { "herb", 1, 1617 },
  ["Earthroot"] = { "herb", 15, 1619 },           ["Mageroyal"] = { "herb", 50, 1620 },
  ["Briarthorn"] = { "herb", 70, 1621 },          ["Bruiseweed"] = { "herb", 100, 1622 },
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
  memory.artisan = memory.artisan or { tried = {}, visited = {}, gain = {}, stat = { nodes = 0, xp = 0, fights = 0 } }
  return memory.artisan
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

-- Mining needs a pick in the bags; any of these will do.
local PICKS = { [2901] = true, [40772] = true, [40892] = true, [40893] = true, [20723] = true }
local PICK = 2901                                    -- Mining Pick, from a vendor of trade supplies
local function has_pick(obs)
  for _, item in ipairs(obs.items or {}) do if PICKS[item.entry] then return true end end
  return false
end

-- Buys a mining pick at the nearest vendor that sells one: true while about it.
-- Three tries that bring none, and mining is left alone until a restart.
local function buy_pick(obs, s)
  local b = s.pick or { tries = 0 }
  s.pick = b
  if b.given_up then return false end
  if b.bought and obs.tick - b.bought < 40 then return true end      -- the pick is on its way into the bags
  if b.bought then b.bought, b.listed, b.tries = nil, nil, b.tries + 1 end
  if b.tries >= 3 or (obs.money or 0) < 100 then
    b.given_up = true
    wb.log("artisan: no mining pick to be had: mining left alone")
    return false
  end
  if not b.at then
    local list = wb.sellers and wb.sellers(PICK, 1)
    b.at = list and list[1]
    if not b.at then
      b.given_up = true
      wb.log("artisan: no vendor of mining picks known on this map: mining left alone")
      return false
    end
    wb.log(string.format("artisan: off to buy a mining pick, %.0f yd", b.at.distance or 0))
  end
  local unit
  for _, u in ipairs(obs.units or {}) do
    if u.entry == b.at.entry and not u.dead and (not unit or u.distance < unit.distance) then unit = u end
  end
  s.doing = "buying a pick"
  if not unit or unit.distance > 30 then wb.move_to(b.at.x, b.at.y, b.at.z) return true end
  if unit.distance > 5 then if not obs.moving then wb.approach(unit.guid, 3) end return true end
  local wares = wb.vendor_items and wb.vendor_items()
  if not b.listed or not wares or wares.npc ~= unit.guid then
    if not b.listed or obs.tick - b.listed > 24 then b.listed = obs.tick wb.vendor(unit.guid) end
    return true
  end
  wb.buy(PICK, 1)
  b.bought = obs.tick
  return true
end

-- Ground we may gather on: every creature there that would attack us at least SAFE levels below.
local function safe(obs, p)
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
  return (s.today or 0) + gain <= (s.allowance or 0) / 100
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
  local got = math.max(level_now(obs) - p.level, 0)
  s.gain[p.name] = math.max(s.gain[p.name] or 0, got)
  local day = math.floor((obs.time or 0) / DAY)
  if s.day ~= day then s.day, s.today = day, 0 end
  s.today = (s.today or 0) + got
  s.stat.xp = s.stat.xp + got
  if got > 0 then wb.log(string.format("artisan: %s gave %.4f of a level", p.name, got)) end
  s.pending = nil
end

-- The node in sight to open: ready, within our skill, allowed, safe, not just tried.
local function node_in_sight(obs, s, have)
  local best
  for _, o in ipairs(obs.objects or {}) do
    local kind = o.name and NODES[o.name]
    local tried = s.tried[o.guid]
    if kind and o.ready and have[kind[1]] and have[kind[1]] >= kind[2] and not (tried and obs.tick < tried)
       and allowed(obs, s, o.name) and safe(obs, o) and (not best or o.distance < best.distance) then
      best = o
    end
  end
  return best
end

-- The nearest place where a node we can gather grows, not visited lately.
local function next_place(obs, s, have)
  local best, far = nil, ROAM
  for name, kind in pairs(NODES) do
    local entry = kind[3]
    local known = wb.object and wb.object(entry)
    if have[kind[1]] and have[kind[1]] >= kind[2] and known and known.name == name and allowed(obs, s, name) then
      for _, p in ipairs(wb.object_spawns and wb.object_spawns(entry, 16) or {}) do
        local key = string.format("%d:%d:%d", obs.map, math.floor(p.x), math.floor(p.y))
        local seen = s.visited[key]
        local d = apart(obs, p)
        if (not s.origin or apart(s.origin, p) <= ROAM) and d < far and not (seen and obs.tick < seen) and safe(obs, p) then best, far = { x = p.x, y = p.y, z = p.z, key = key }, d end
      end
    end
  end
  return best
end

-- One tick of free time. foes: those engaged with us (from escort.lua's field.engaged).
function M.step(obs, foes)
  local s = store()
  if not s.on then return false end
  if obs.dead or obs.ghost then return false end
  -- Where free time began: the first tick after a while not asked (left the
  -- party, switched on, a restart). Gathering stays within ROAM of it, and
  -- M.back walks there when the party wants us again.
  if not s.asked or obs.tick - s.asked > 8 or obs.tick < s.asked then
    s.origin = { map = obs.map, x = obs.x, y = obs.y, z = obs.z }
  end
  s.asked = obs.tick
  settle(obs, s)
  if obs.tick % 240 == 0 then
    wb.log(string.format("artisan: stat nodes=%d xp=%.4f fights=%d today=%.4f allowance=%.2f%% doing=%s",
      s.stat.nodes, s.stat.xp, s.stat.fights, s.today or 0, s.allowance or 0, s.doing or "none"))
  end
  -- 1. Whatever is on us: fought, nothing pulled.
  for _, f in ipairs(foes or {}) do
    if f.target == obs.guid then
      if s.doing ~= "fight" then s.stat.fights = s.stat.fights + 1 end
      s.doing = "fight"
      combat.fight(obs, f)
      return true
    end
  end
  if s.pending or (obs.loot and (obs.loot.stage == "opening" or obs.loot.stage == "taking")) or obs.casting_spell then
    s.doing = "gathering"
    return true                                   -- Hold still while the node is worked.
  end
  -- 4. Bags nearly full: the stretch is over.
  if obs.free_slots <= 2 or memory.bags_full then
    if s.doing ~= "full" then wb.log("artisan: bags full, gathering ends") end
    s.doing = "full"
    return false
  end
  local have = skills()
  if have.mine and not has_pick(obs) then
    if buy_pick(obs, s) then return true end
    have.mine = nil
  end
  if not next(have) then
    if s.doing ~= "unskilled" then wb.log("artisan: no gathering profession") end
    s.doing = "unskilled"
    return false
  end
  -- 2. A node in sight.
  local node = node_in_sight(obs, s, have)
  if node then
    s.doing = "to " .. node.name
    if node.distance > NEAR then
      wb.move_to(node.x, node.y, node.z)
      return true
    end
    if obs.moving then wb.stop() end
    s.tried[node.guid] = obs.tick + TRIED
    local sent, id = wb.use_object(node.guid)
    s.pending = { name = node.name, level = level_now(obs), tick = obs.tick, id = id, sent = sent }
    s.stat.nodes = s.stat.nodes + 1
    return true
  end
  -- 3. A place where nodes grow.
  local place = s.place
  if place and apart(obs, place) < 30 then
    s.visited[place.key] = obs.tick + AGAIN
    s.place, place = nil, nil
  end
  place = place or next_place(obs, s, have)
  if place then
    s.place, s.doing = place, "walking"
    wb.move_to(place.x, place.y, place.z)
    return true
  end
  s.doing = "nothing near"
  return false
end

-- Back to where free time began, for the party side to call once invited
-- with the leader out of sight: true while walking, false once there (or with
-- no such place, or another map). The place is forgotten once reached.
function M.back(obs)
  local s = store()
  local o = s.origin
  if not o or o.map ~= obs.map then return false end
  if apart(obs, o) <= 15 then s.origin = nil return false end
  if s.doing ~= "back" then wb.log(string.format("artisan: back to where free time began, %.0f yd", apart(obs, o))) end
  s.doing, s.place = "back", nil
  wb.move_to(o.x, o.y, o.z)
  return true
end

function M.input(text)
  local s = store()
  if text == "artisan on" then s.on = true wb.log("artisan: on")
  elseif text == "artisan off" then s.on, s.place = nil, nil wb.stop() wb.log("artisan: off")
  elseif string.match(text, "^artisan xp ") then
    s.allowance = tonumber(string.match(text, "^artisan xp ([%d%.]+)")) or 0
    wb.log(string.format("artisan: experience allowance %.2f%% of a level a day", s.allowance))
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
