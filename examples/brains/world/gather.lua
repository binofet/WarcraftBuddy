-- Gathering in the field, on the way and never at the price of a fight:
-- skinning what we have killed, mining and picking herbs (mine.lua). trades.lua (in town)
-- learns the skill and buys the tool.
--
--   gather.step(obs)   -- true when it used the tick
--
-- Reads memory.trades.want[skill line]: set once the skill is learned and the
-- tool is in the bags.

local M = {}

local SKINNING_LINE, MINING_LINE, HERB_LINE = 393, 186, 182
-- A rank learned takes the place of the one before: the server does not even
-- answer a press of the old one (Rook, a Journeyman, got one hide from 31 wolves, 24 Dec).
local RANKS = { [8613] = 1, [8617] = 2, [8618] = 3, [10768] = 4, [32678] = 5, [50305] = 6 }
local function skinning()
  local best = 8613
  for _, s in ipairs(wb.spellbook and wb.spellbook() or {}) do
    if (RANKS[s.id] or 0) > RANKS[best] then best = s.id end
  end
  return best
end
local SKINNABLE = 0x04000000            -- unit flag: emptied, and its hide is still on

local function store()
  local g = memory.gather or { tried = {}, skinned = 0 }
  memory.gather = g
  return g
end

-- The stream's camera is told (wb.show, for a client that has it) once a pile of beasts is being skinned: it needs up to
-- a minute to come, and most hides are the only one. Of 8,626 in three hours (26 Dec, 918 of us) another followed within
-- 30 to 150 s after 43 in 100; after the fourth in three minutes, after 62.
local PILE, PILE_TICKS, SHOW = 4, 720, 120
local function show(obs, g)
  local lately = {}
  for _, at in ipairs(g.lately or {}) do if obs.tick >= at and obs.tick - at < PILE_TICKS then lately[#lately + 1] = at end end
  lately[#lately + 1] = obs.tick
  g.lately = lately
  local f = rawget(wb, "show")
  if f and #lately >= PILE and obs.free_slots > 1 then f("skinning", SHOW) end
end

local function skin(obs)
  local g = store()
  local last = obs.presses[1]
  if g.at and obs.tick - g.at < 24 and last and last.spell == g.spell then
    if last.stage == "sent" or last.stage == "started" then g.why = "cast-" .. last.stage return true end
    if g.press ~= last.id and last.stage ~= "failed" and last.stage ~= "unknown" then
      g.press, g.skinned = last.id, g.skinned + 1
      wb.log("skinned one, " .. g.skinned .. " so far")
      show(obs, g)
      if g.hide then                    -- The hide is a second loot on the same corpse.
        g.why = "hide"
        wb.loot(g.hide)
        return true
      end
    end
  end
  if obs.free_slots < 1 or memory.bags_full then return false end
  for _, unit in ipairs(obs.units) do
    if unit.dead and not unit.lootable and unit.distance < 25 and math.floor(unit.unit_flags / SKINNABLE) % 2 == 1 and
       (g.tried[unit.guid] or 0) < 3 then
      g.from = g.from or {}
      g.from[unit.guid] = g.from[unit.guid] or obs.tick
      if obs.tick - g.from[unit.guid] > 80 then      -- Twenty seconds at most for one.
        g.tried[unit.guid] = 9
        if obs.moving then wb.stop() end
        return false
      end
      g.why = unit.distance > 4 and "walk" or "cast"
      if unit.distance > 4 then
        if not obs.moving then
          g.tried[unit.guid] = (g.tried[unit.guid] or 0) + 0.5
          wb.approach(unit.guid, 3)
        end
      elseif obs.moving then
        wb.stop()
      else
        g.tried[unit.guid], g.at = (g.tried[unit.guid] or 0) + 1, obs.tick
        g.hide = unit.guid
        g.spell = skinning()
        wb.cast(g.spell, unit.guid)
      end
      return true
    end
  end
  return false
end

function M.step(obs)
  local want = memory.trades and memory.trades.want
  if not want or obs.in_combat then return false end
  if want[SKINNING_LINE] and skin(obs) then return true end
  if not (want[MINING_LINE] or want[HERB_LINE]) or not include("mine").step(obs) then return false end
  store().why = "mine"                    -- life.lua reads it, also of one who never skinned
  return true
end

return M
