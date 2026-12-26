-- The first two minutes of a child's life (world/birth.lua), for the stream and
-- the count of births: a notice at its first login, two minutes near where it
-- came into the world, and the moment as it sets out. See tirion-rebirth-design.md, 6c.
--
-- Only for a life with parents (genes.child, lineage.lua), and once in it: for
-- everybody else step() returns at once. It waits for nobody: with no camera it
-- sets out after the same two minutes. A creature that attacks is fought at once.
--
--   birth.step(obs, record)     -- each tick, with lineage's record; true while it stands
local M = {}

local NOTICE = 120                    -- seconds from the notice to the moment (Kalecgos: the slowest of 361 cameras took 88)
local WAVE = 105                      -- when it waves: the camera is there from about here
local AGAIN = 240                     -- ticks before a line that could not be written is tried again
local RACE = { "human", "orc", "dwarf", "night elf", "undead", "tauren", "gnome", "troll", [10] = "blood elf", [11] = "draenei" }
local CLASS = { "warrior", "paladin", "hunter", "rogue", "priest", "death knight", "shaman", "mage", "warlock", [11] = "druid" }

local function tell(obs, life, stage, more)
  local played = rawget(wb, "played") and wb.played()
  local parents = {}
  for i, p in ipairs(life.parents) do parents[i] = { guid = p.guid, name = p.name } end
  local e = { event = "birth", stage = stage, id = obs.guid .. "-birth-1", guid = obs.guid, name = life.name or wb.name, race = RACE[obs.race], class = CLASS[obs.class],
              faction = life.faction, level = obs.level, hours = type(played) == "number" and math.floor(played / 360) / 10 or nil,
              generation = life.generation, parents = parents }
  for k, v in pairs(more or {}) do e[k] = v end
  local ok, written = pcall(wb.life_event, e)
  if not (ok and written) then wb.log("birth: the " .. stage .. " could not be written: " .. tostring(written)) end
  return ok and written and true or false
end

function M.step(obs, rec)
  local life = type(rec) == "table" and rec.life
  if type(life) ~= "table" or type(life.parents) ~= "table" or #life.parents < 2 or life.welcomed then return false end
  if not rawget(wb, "life_event") then return false end           -- An older client: welcomed once it has a newer one.
  local s = type(memory.birth) == "table" and memory.birth or nil
  if not s then
    s = { at = obs.tick }
    memory.birth = s
    tell(obs, life, "notice", { moment_in = NOTICE })
    if rawget(wb, "show") then wb.show("birth", NOTICE + 15) end
    wb.log("birth: two minutes here, then out into the world")
  end
  local since = (obs.tick - s.at) / 4
  if since >= NOTICE or since < 0 then
    -- The moment counts the birth, so it is not given up; but nobody stands about for it.
    if not s.tried or obs.tick - s.tried >= AGAIN or obs.tick < s.tried then
      s.tried = obs.tick
      if tell(obs, life, "moment") then
        life.welcomed = true
        if memory.lineage then memory.lineage.urgent = true end   -- into the kept file at its next write, not in ten minutes
        wb.log("birth: sets out")
      end
    end
    return false
  end
  if obs.in_combat or obs.dead or obs.ghost then return false end
  if since >= WAVE and not s.waved then
    s.waved = true
    if rawget(wb, "emote") then wb.emote("wave") end
  end
  if obs.moving then wb.stop() end            -- A walk still under way after a fight.
  return true
end

return M
