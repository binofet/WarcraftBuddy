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
-- Who has the tick: the raid half while a raid is called (its memory.raid) or
-- in any map that is no continent or battleground, dead or a ghost too. Else
-- life. A call reaches the raid half while life ticks: every input and message
-- goes to both halves (the raid's own lines, rd rg rh ri rn ro rs rt, to the raid
-- half only). Life gives the tick up at a safe point (out of combat), or after
-- two minutes all the same, and is told "rest"; it is told "go" when the raid
-- ends. Battlegrounds are off for raiders ("wind down", once).
--
-- Until Malfurion's protected list exists, nothing leaves a raider's bags while
-- life ticks: wb.sell, wb.auction_sell, wb.trade_put, wb.destroy and a letter
-- with goods are refused in the life half. Gathering, crafting and the watch
-- go on.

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
  base.mail_send = wb.mail_send
  base.taken = true
end

local SAFE_WAIT = 480                     -- Ticks (two minutes) life may take to reach a safe point.
local OPEN = { [0] = true, [1] = true, [530] = true, [571] = true,           -- Continents ...
               [30] = true, [489] = true, [529] = true, [566] = true, [607] = true, [628] = true }  -- ... and battlegrounds.
local RAID_WORDS = { rd = true, rg = true, rh = true, ri = true, rn = true, ro = true, rs = true, rt = true }

-- The raid half's names: the files raid/raid.lua finds from raid/, found from
-- here, and under names life never uses. From raid/, "tank" and "raid/tank" are
-- one file held twice; they stay two here ("raid/tank" and "brains/raid/tank").
local raid_names = {}
local function raid_include(name)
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
    if not r.refused_said or r.refused_said ~= what then
      r.refused_said = what
      wb.log("raider: " .. what .. " refused: nothing leaves the bags before the protected list")
    end
    return nil, "a raider keeps its bags"
  end
end
local KEEP_BAGS = {
  sell = refused("selling"),
  auction_sell = refused("an auction"),
  trade_put = refused("a trade"),
  destroy = refused("destroying"),
}

local halves = {
  raid = { name = "raid", side = "raid_side", include = raid_include, own = {} },
  life = { name = "life", side = "life_side", include = base.include, own = {} },
}

-- Runs fn in a half: its memory, its include, its wb. Everything is put back
-- afterwards, also when fn fails (and the error then goes on).
local function within(h, fn, ...)
  local w = wb
  for k, v in pairs(h.own) do w[k] = v end
  if h.name == "life" then
    for k, v in pairs(KEEP_BAGS) do w[k] = v end
    local send = base.mail_send
    w.mail_send = function(box, to, subject, body, money, items, ...)
      if not send or (type(items) == "table" and next(items)) then return refused("a letter with goods")() end
      return send(box, to, subject, body, money, items, ...)
    end
  end
  memory, include = root[h.side], h.include
  local res = { pcall(fn, ...) }
  memory, include = root, base.include
  -- What the half put into wb is its own from now on; wb goes back to the harness's.
  local guard = h.name == "life" and KEEP_BAGS or {}
  for k, v in pairs(w) do
    if base.wb[k] ~= v and not guard[k] and not (h.name == "life" and k == "mail_send") then h.own[k] = v end
  end
  for k in pairs(h.own) do w[k] = base.wb[k] end
  for k in pairs(guard) do w[k] = base.wb[k] end
  if h.name == "life" then w.mail_send = base.wb.mail_send end
  if not res[1] then error(res[2], 0) end
  return unpack(res, 2)
end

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

local function call(h, what, ...)
  local f = h.handlers[what]
  if f then return within(h, f, ...) end
end

-- The raid's call, kept here, outside both halves.
local function look_at_raid()
  local r = root.raider
  local called = root.raid_side.raid ~= nil
  if called ~= (r.called or false) then
    r.called = called or nil
    wb.log("raider: " .. (called and ("called: " .. tostring(root.raid_side.raid)) or "the raid is over"))
  end
end

local function tell_life(text)
  local ok, err = pcall(call, halves.life, "on_input", text)
  if not ok then wb.log("raider: life did not take '" .. text .. "': " .. tostring(err)) end
end

function decide(obs)
  local r = root.raider
  if not r.wound then r.wound = true tell_life("wind down") end
  look_at_raid()
  local inside = not OPEN[obs.map]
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
    if want == "raid" then tell_life("rest") end
    if want == "life" and r.owner == "raid" then tell_life("go") end
    wb.log(string.format("raider: the tick to %s%s", want, inside and " (inside)" or ""))
    r.owner, r.asked = want, nil
  end
  local h = halves[want]
  local took = call(h, "decide", obs)
  if want == "raid" then look_at_raid() end
  return took
end

-- An input goes to both halves; it is wrong only when neither takes it.
function on_input(text)
  local raid_ok, raid_err = pcall(call, halves.raid, "on_input", text)
  look_at_raid()
  local life_ok, life_err = pcall(call, halves.life, "on_input", text)
  if not raid_ok and not life_ok then error("raid: " .. tostring(raid_err) .. "; life: " .. tostring(life_err), 0) end
end

function on_message(peer, text)
  call(halves.raid, "on_message", peer, text)
  look_at_raid()
  if RAID_WORDS[string.match(text, "^(%S+)") or ""] then return end
  call(halves.life, "on_message", peer, text)
end

function on_invite(name)
  call(halves.raid, "on_invite", name)
end
