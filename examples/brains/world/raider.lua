-- A raider between raids: the raid policy (raid/raid.lua, Uther) and the life
-- policy (world/resident.lua, Tirion) in one Lua state, two halves (plan A,
-- Thrall, Uther and Tirion, 24 Dec).
--
--   brain = lua:examples/brains/world/raider.lua
--
-- Each half has its own of what one policy would have alone:
--   memory    memory.raid_side and memory.life_side; the global `memory` points
--             at a half's table while that half runs.
--   modules   its own include cache: life includes by the bare name (from
--             world/, as resident.lua does), the raid by "brains/..." (the same
--             files as from raid/), so the file locals of class, combat, water
--             and the rest are never shared.
--   wb        what a half puts into the wb table (resident.lua's hearthstone
--             guard, party.lua's movement) is in place only while that half runs.
-- What raider.lua itself keeps is in memory.raider: the raid's call and who
-- has the tick, outside both halves.
--
-- Who has the tick: the raid half unless it has released us (its memory.free is
-- true: Uther's "free" order; nil again at his "raid" order), and always
-- inside (a dungeon or raid by wb.map_kind; on a build without it, any map that
-- is no continent, battleground or the Deeprun Tram), dead or a ghost too. Else
-- life. Life gives the tick up at a safe point (out of combat), or after two
-- minutes all the same; while the raid has the tick, life simply is not run.
-- Battlegrounds are off for raiders ("wind down", once).
--
-- Inputs (Thrall, #584): the raid's orders (raid, guest, leader, stop, go, hold,
-- pull, release, rest, start, unbuffed, free) go to the raid half only, always. For
-- life: "life rest", "life go", "life why" and so on, the word after "life"
-- handed on; any other input (trade ..., artisan ...) is life's as it stands.
-- The raid's own lines (rd rg rh ri rn ro rs rt) go to the raid half, always;
-- any other message to the half that has the tick. An invitation is the raid's while a raid is called, inside,
-- or from one of the raid's roster; else life's.
--
-- While life ticks the raid half's on_message and on_invite still run, with the
-- raid's wb. What they can press from there (raid.lua, 24 Dec): wb.invite (the
-- leader's "ri"), wb.tell ("rn" to the leader, when the build cannot speak to an
-- NPC), wb.accept_invite and wb.decline_invite. Nothing that moves, casts or
-- touches a bag.
--
-- A raider's bags, gear and gold are kept while life ticks. Refused in the life half:
--   wb.sell, wb.auction_sell, wb.trade_put, wb.destroy,   what the protected list keeps (keep.lua, Malfurion:
--     and goods in a letter                               worn, the second gear set, raid consumables,
--                                                         ammunition, reagents, tokens, epics ...) and what is
--                                                         not in the bags this tick. Anything else may go:
--                                                         a potion brewed for a resident, a herb, a grey.
--                                                         All of it is refused, as before, while the list or
--                                                         the second gear set (raid/data: fire_gear,
--                                                         cool_gear) cannot be read.
--   wb.equip                                              nothing worn changes
--   wb.use_item on a consumable (item class 0) that is no food, drink or bandage,
--     and on anything not in the bags this tick           potions, flasks, elixirs, runes stay
--   wb.mail_return, wb.mail_delete                        no letter is lost
--   wb.trade_gold; wb.mail_send above 1 gold              the repair money stays
-- Gathering, crafting and the watch go on.

memory = memory or {}
memory.raider = memory.raider or {}
memory.raid_side = memory.raid_side or {}
memory.life_side = memory.life_side or {}
local root = memory

-- The harness's own include and wb functions, taken once (a reload keeps them).
raider_base = raider_base or { include = include, wb = {} }
local base = raider_base
if not base.taken then
  for k, v in pairs(wb) do base.wb[k] = v end
  base.mail_send, base.use_item = wb.mail_send, wb.use_item
  base.taken = true
end

local SAFE_WAIT = 480                     -- Ticks (two minutes) life may take to reach a safe point.
local OPEN = { [0] = true, [1] = true, [530] = true, [571] = true,           -- Continents ...
               [30] = true, [489] = true, [529] = true, [566] = true, [607] = true, [628] = true,  -- ... battlegrounds ...
               [369] = true }                                                -- ... and the Deeprun Tram.
local RAID_WORDS = { rd = true, rg = true, rh = true, ri = true, rn = true, ro = true, rs = true, rt = true }
-- The first word of each order raid.lua's on_input takes.
local RAID_ORDERS = { raid = true, guest = true, leader = true, stop = true, go = true, hold = true, pull = true,
                      release = true, rest = true, start = true, unbuffed = true, free = true }
local PURSE = 10000                       -- Copper a letter of life's may carry.
local FOOD_DRINK, BANDAGE = 5, 7          -- Consumable subclasses life may use.

-- The raid half's names: the files raid/raid.lua finds from raid/, found from
-- here, and under names life never uses. From raid/, "tank" and "raid/tank" are
-- one file held twice; they stay two here ("raid/tank" and "brains/raid/tank").
local raid_names = {}
base.raid_asked = {}                      -- Every name asked for; for dev/brain-checks/raider_real.lua.
local function raid_include(name)
  base.raid_asked[name] = true
  local real = raid_names[name]
  if not real then
    if string.find(name, "/") then
      real = "brains/" .. name
    else
      local ok, err = pcall(base.include, "raid/" .. name)
      if ok then real = "raid/" .. name
      elseif string.find(tostring(err), "include: cannot read", 1, true) then real = "brains/" .. name
      else error(err, 0) end
    end
    raid_names[name] = real
  end
  return base.include(real)
end

local function refused(what)
  return function()
    local r = root.raider
    if r.refused_said ~= what then
      r.refused_said = what
      wb.log("raider: " .. what .. " refused: a raider's bags, gear and gold are kept while life ticks")
    end
    return nil, "a raider keeps its bags"
  end
end
local carried = {}                        -- guid -> entry, of this tick's bags.
local worn, held = {}, {}                 -- guid -> true for what is worn; entry -> true for what is in the bags.
local now                                 -- This tick's observation: the protected list asks our class.
local no_use, no_letter = refused("using a consumable"), refused("a letter with kept goods or over 1 gold")

-- The protected list, raider.lua's own copy, and the second gear set from the raid's data.
-- Either missing: nil, and nothing leaves a bag.
local keep_list, gear
local function protected_list()
  if keep_list == nil then
    local ok, k = pcall(base.include, "keep")
    keep_list = ok and type(k) == "table" and type(k.keep) == "function" and k or false
  end
  if gear == nil then
    local ok, d = pcall(raid_include, "data")
    gear = false
    if ok and type(d) == "table" and type(d.fire_gear) == "table" and type(d.cool_gear) == "table" then
      gear = {}
      for _, list in ipairs({ d.fire_gear, d.cool_gear }) do for _, pair in ipairs(list) do gear[pair[1]] = true end end
      if d.fire_potion then gear[d.fire_potion] = true end
    end
  end
  if not keep_list or not gear then return nil end
  keep_list.set = function(_, item) return gear[item.entry] == true end
  return keep_list
end

-- Whether a thing may leave the bags: x is a guid of this tick's bags, or an item entry (a trade puts by entry).
local function may_go(x)
  local list = protected_list()
  if not list or not now then return false end
  local entry = carried[x] or type(x) == "number" and held[x] and x
  if not entry then return false end
  return not list.keep(now, { entry = entry, guid = carried[x] and x or nil, worn = worn[x] })
end
-- which: the place of the item among the arguments.
local function unless_kept(name, what, which)
  local no = refused(what)
  return function(...)
    if may_go((select(which or 1, ...))) then return base.wb[name](...) end
    return no()
  end
end
local LIFE_GUARD = {
  sell = unless_kept("sell", "selling"),
  auction_sell = unless_kept("auction_sell", "an auction", 2),
  trade_put = unless_kept("trade_put", "a trade"),
  trade_gold = refused("gold in a trade"),
  destroy = unless_kept("destroy", "destroying"),
  equip = refused("wearing"),
  mail_return = refused("returning a letter"),
  mail_delete = refused("deleting a letter"),
  use_item = function(guid, ...)
    local entry = carried[guid]
    local f = entry and wb.item and wb.item(entry)
    if not f or (f.class == 0 and f.subclass ~= FOOD_DRINK and f.subclass ~= BANDAGE) then return no_use() end
    return base.use_item(guid, ...)
  end,
  mail_send = function(box, to, subject, body, money, items, ...)
    if not base.mail_send or (tonumber(money) or 0) > PURSE then return no_letter() end
    for _, guid in ipairs(type(items) == "table" and items or {}) do if not may_go(guid) then return no_letter() end end
    return base.mail_send(box, to, subject, body, money, items, ...)
  end,
}
local NO_GUARD = {}

local halves = {
  raid = { name = "raid", side = "raid_side", include = raid_include, own = {} },
  life = { name = "life", side = "life_side", include = base.include, own = {} },
}

-- Runs fn in a half: its memory, its include, its wb. Everything is put back
-- afterwards, also when fn fails (and the error then goes on).
local function within(h, fn, ...)
  local w = wb
  local guard = h.name == "life" and LIFE_GUARD or NO_GUARD
  -- The guards first, the half's own on top: what life wrapped (its hearthstone
  -- guard round wb.use_item) wraps the guard, never the harness's function.
  for k, v in pairs(guard) do w[k] = v end
  for k, v in pairs(h.own) do w[k] = v end
  memory, include = root[h.side], h.include
  local res = { pcall(fn, ...) }
  memory, include = root, base.include
  -- What the half put into wb is its own from now on; wb goes back to the harness's.
  for k, v in pairs(w) do
    if base.wb[k] ~= v and guard[k] ~= v then h.own[k] = v end
  end
  for k in pairs(h.own) do w[k] = base.wb[k] end
  for k in pairs(guard) do w[k] = base.wb[k] end
  if not res[1] then error(res[2], 0) end
  return unpack(res, 2)
end

-- For dev/brain-checks/raider_real.lua: an include as the raid half makes it.
base.raid_include = function(name) return within(halves.raid, function() return include(name) end) end

-- Loading a half: its policy file defines decide and the on_ handlers as globals;
-- taken from there (or from what the file returns), then the globals are cleared.
local function load(h, file)
  local handlers = within(h, function()
    decide, on_input, on_message, on_invite = nil, nil, nil, nil
    local got = include(file)
    local t = type(got) == "table" and got or {}
    return { decide = t.decide or decide, on_input = t.on_input or on_input,
             on_message = t.on_message or on_message, on_invite = t.on_invite or on_invite }
  end)
  h.handlers = handlers
end
load(halves.raid, "raid/raid")
load(halves.life, "resident")
-- Life's own copy of the protected list learns the second gear set too, so its rules do not even ask
-- for what the guard would refuse.
if protected_list() then
  pcall(within, halves.life, function() include("keep").set = function(_, item) return gear[item.entry] == true end end)
end

local function call(h, what, ...)
  local f = h.handlers[what]
  if f then return within(h, f, ...) end
end

-- The raid's call, kept here, outside both halves.
local function look_at_raid()
  local r = root.raider
  -- memory.raid names a raider's raid for good, so it is no sign (Uther, #584): called
  -- unless released. A raid.lua without "free" never releases, and life never ticks.
  local called = root.raid_side.free ~= true
  if called ~= (r.called or false) then
    r.called = called or nil
    wb.log("raider: " .. (called and ("called: " .. tostring(root.raid_side.raid)) or "released"))
  end
end

local raid_data
local function on_roster(name)
  if raid_data == nil then
    local ok, d = pcall(raid_include, "data")
    raid_data = ok and type(d) == "table" and d or false
  end
  return raid_data and type(raid_data.role) == "table" and raid_data.role[string.lower(name)] ~= nil
end

local function tell_life(text)
  local ok, err = pcall(call, halves.life, "on_input", text)
  if not ok then wb.log("raider: life did not take '" .. text .. "': " .. tostring(err)) end
end

function decide(obs)
  local r = root.raider
  if not r.wound then r.wound = true tell_life("wind down") end
  look_at_raid()
  for k in pairs(carried) do carried[k] = nil end
  for k in pairs(worn) do worn[k] = nil end
  for k in pairs(held) do held[k] = nil end
  now = obs
  for _, item in ipairs(obs.items or {}) do
    if item.guid then carried[item.guid] = item.entry end
    if item.guid and item.worn then worn[item.guid] = true elseif item.entry then held[item.entry] = true end
  end
  -- Inside: a dungeon or a raid by wb.map_kind (builds from 24 Dec 16:04); where the
  -- build has none, or does not know the map, any map not on the open list.
  local kind = wb.map_kind and wb.map_kind(obs.map)
  local inside = kind == "dungeon" or kind == "raid"
  if kind == nil then inside = not OPEN[obs.map] end
  r.inside = inside or nil
  local want = (r.called or inside) and "raid" or "life"
  if want == "raid" and r.owner ~= "raid" and not inside then
    -- Life finishes at a safe point first, two minutes at most.
    r.asked = r.asked or obs.tick
    local safe = not obs.in_combat
    if not safe and obs.tick - r.asked < SAFE_WAIT then
      return call(halves.life, "decide", obs)
    end
  end
  if want ~= r.owner then
    wb.log(string.format("raider: the tick to %s%s", want, inside and " (inside)" or ""))
    r.owner, r.asked = want, nil
  end
  local h = halves[want]
  local took = call(h, "decide", obs)
  if want == "raid" then look_at_raid() end
  return took
end

-- The raid's orders to the raid half only; "life <word>" and everything else to life only.
function on_input(text)
  local first = string.match(text, "^(%S+)") or ""
  if first == "life" then
    return call(halves.life, "on_input", string.match(text, "^life%s+(.+)$") or "")
  elseif RAID_ORDERS[first] then
    call(halves.raid, "on_input", text)
    look_at_raid()
  else
    return call(halves.life, "on_input", text)
  end
end

-- The raid's own lines to the raid half, always. Any other line to the half that
-- has the tick only: both hold a water.lua, and one "water ask" answered by both
-- would be two answers and two trades (Uther, #584).
function on_message(peer, text)
  if RAID_WORDS[string.match(text, "^(%S+)") or ""] or root.raider.owner == "raid" then
    call(halves.raid, "on_message", peer, text)
    look_at_raid()
  else
    call(halves.life, "on_message", peer, text)
  end
end

function on_invite(name)
  local r = root.raider
  if r.called or r.inside or on_roster(name) then return call(halves.raid, "on_invite", name) end
  return call(halves.life, "on_invite", name)
end
