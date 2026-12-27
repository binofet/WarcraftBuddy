-- Zul'Gurub's coins and bijous, handed in on Yojamba Isle for the Zandalar Tribe's good opinion.
-- 728 bag slots of the forty were full of them, and loot was passed on for want of room (27 Dec).
--
--   coins.order(text)   "handin": all we carry; "handin off"
--   coins.run(obs)      out of a fight, every tick: true while it is at it
--
-- Vinchaxa takes one each of three kinds for an Honor Token, again and again; a bijou is destroyed at
-- the Altar of Zanza (Spell.dbc 24377: 75 with faction 270). Places and quests from AzerothCore's
-- published tables (creature 15070; gameobject 180375; quests 8195, 8238, 8239).
local camp = include("camp")
local M = {}
local TAKER = { entry = 15070, name = "Vinchaxa", x = -11842.3, y = 1295.5, z = 0.8 }
local ALTAR = { name = "the Altar of Zanza", x = -11809.9, y = 1367.0, z = 0.5 }
local SETS = { [8195] = { 19698, 19699, 19700 }, [8238] = { 19701, 19702, 19703 }, [8239] = { 19704, 19705, 19706 } }
local ORDER = { 8195, 8238, 8239 }
local FIRST, LAST = 19707, 19715      -- the bijous, one for each colour
local NEAR = 4                        -- yards: he is spoken to and the altar reached from there (both reach five)

local function count(list, from, to)
  local n = 0
  for _, item in ipairs(list) do if item.entry >= from and item.entry <= (to or from) then n = n + (item.count or 1) end end
  return n
end
function M.sets(list, quest)
  local least
  for _, entry in ipairs(SETS[quest]) do least = math.min(least or 1e9, count(list, entry)) end
  return least
end

function M.order(text)
  if text == "handin" then memory.handin = {} return true end
  if text == "handin off" then memory.handin = nil return true end
  return false
end

function M.run(obs)
  local h = memory.handin
  if type(h) ~= "table" or obs.in_combat or obs.dead or obs.ghost then return false end
  local list = camp.holdings(obs)
  local coins, bijous = count(list, 19698, 19706), count(list, FIRST, LAST)
  if not h.coins then
    h.coins, h.bijous = coins, bijous
    wb.log(string.format("HANDIN begins: %d coins, %d bijous, %d tokens, %d slots free", coins, bijous, count(list, 19858), obs.free_slots or -1))
  end
  local function over(why)
    wb.log(string.format("HANDIN over, %s: %d coins and %d bijous given, %d and %d left, %d tokens, %d slots free", why,
                         h.coins - coins, h.bijous - bijous, coins, bijous, count(list, 19858), obs.free_slots or -1))
    memory.handin = nil
    return false
  end
  local quest, stone
  for _, id in ipairs(ORDER) do if not quest and M.sets(list, id) > 0 then quest = id end end
  if not quest then for _, item in ipairs(list) do if not stone and item.entry >= FIRST and item.entry <= LAST then stone = item end end end
  if not quest and not stone then return over("nothing more to give") end
  local to = quest and TAKER or ALTAR
  if obs.map ~= 0 then return over("not on the isle's map") end
  if (obs.x - to.x) ^ 2 + (obs.y - to.y) ^ 2 > NEAR ^ 2 then
    if not obs.moving then
      local place = string.format("%.0f %.0f", obs.x, obs.y)      -- as far as last time and no farther: no way
      if h.from == place then return over("no way to " .. to.name) end
      h.from = place
      wb.move_to(to.x, to.y, to.z)
    end
    return true
  end
  h.from = nil
  if obs.moving then wb.stop() return true end
  if wb.mounted and wb.mounted() then wb.dismount() return true end
  -- One at a time: the next when the last one's answer is here.
  if obs.casting_spell then return true end
  for _, e in ipairs(obs.errands or {}) do if e.stage == "sent" then return true end end
  if h.asked and obs.tick >= h.asked and obs.tick - h.asked < 4 then return true end
  local left = coins + bijous
  if h.left == left then
    if h.again then return over(quest and "he did not take them" or "the altar did not take it") end
    h.again = true
  else h.again = nil end
  h.left, h.asked = left, obs.tick
  if stone then wb.use_item(stone.guid) return true end
  for _, u in ipairs(obs.units or {}) do if u.entry == TAKER.entry and not u.dead then h.guid = u.guid end end
  if not h.guid then return over(TAKER.name .. " is not here") end
  wb.quest_turn_in(h.guid, quest, 0)
  return true
end

return M
