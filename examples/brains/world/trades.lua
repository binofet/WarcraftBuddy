-- Professions, the part done in town: choosing, learning, tools. The gathering
-- itself is gather.lua's; errands.lua calls this when it has nothing to do.
--
--   local trades = include("trades")
--   trades.step(obs, reach)   -- true while on the way to a teacher or a tool
--   memory.trades = { want = { [skill line] = true }, keep = { [item entry] = true } }
--
-- A skill is in `want` once it is known and its tool is in the bags. `keep` is
-- never sold. First comes skinning: beasts are most of what we kill, it costs
-- coppers, and the leather is money.
--
-- A character set to another path learns that instead, and no skinning, so
-- both profession slots stay free for it:
--   trades.input("trade alchemist")   -- Herbalism and Alchemy, first rank each
--   trades.input("trade none")        -- back to skinning
-- The setting is kept in wb.kept().trades.path, over a restart. Only the
-- first rank: artisan.lua (Malfurion) trains the rest, brews and sells.

local travel = include("travel")
local M = {}

-- The reference table knows who teaches a craft but not which one, so by name;
-- the trainer's own list has the last word.
local CRAFTS = {
  { line = 393, spell = "Skinning", lesson = "Apprentice Skinner", tool = 7005, level = 5,
    teachers = { ["Helene Peltskinner"] = true, ["Maris Granger"] = true, ["Balthus Stoneflayer"] = true, ["Radnaal Maneweaver"] = true,
                 ["Eladriel"] = true, ["Gurf"] = true, ["Thuwd"] = true, ["Rand Rhobart"] = true, ["Yonn Deepcut"] = true,
                 ["Dranh"] = true, ["Mooranta"] = true, ["Killian Hagey"] = true, ["Mathreyn"] = true } },
}
-- By skill line, and the trainer by the title under his name: a rank once
-- learned replaces the spell before it, so the name alone can mislead.
local HERBALISM = { line = 182, spell = "Herb Gathering", lesson = "Apprentice Herbalist", level = 5, title = "Herbalism" }
local ALCHEMY = { line = 171, spell = "Alchemy", lesson = "Apprentice Alchemist", level = 5, title = "Alchemy" }
local PATHS = { alchemist = { HERBALISM, ALCHEMY } }
local PROFESSION_TRAINER = 0x40

-- The path set for this character, or nil (skinning).
-- Read from the kept file once a process and remembered: wb.kept() parses
-- the whole file on every call (1.3 ms for Zosdan's 43 KB), and this is asked
-- every fourth tick of a character with no errand (Thrall, 24 Dec: the
-- newcomers' processes each over a core). M.input is the only writer.
local path_read, path_now = false, nil
function M.path()
  if not path_read and wb.kept then
    local k = wb.kept()
    local p = type(k) == "table" and type(k.trades) == "table" and k.trades.path
    path_read, path_now = true, PATHS[p] and p or nil
  end
  return path_now
end

-- "trade alchemist" or "trade none": true when the text was ours.
function M.input(text)
  local p = type(text) == "string" and text:match("^trade (%a+)$")
  if not p or not (PATHS[p] or p == "none") then return false end
  if not (wb.keep and wb.kept) then return false end
  local k = wb.kept() or {}
  k.trades = type(k.trades) == "table" and k.trades or {}
  k.trades.path = p ~= "none" and p or nil
  wb.keep(k)
  path_read, path_now = true, p ~= "none" and p or nil
  if memory.trades then memory.trades.job = nil end
  wb.log("trade: path " .. p)
  return true
end

local function has_line(line)
  for _, s in ipairs(wb.skills and wb.skills() or {}) do
    if s.id == line then return true end
  end
end
local SPARE = 60              -- coppers left over once lesson and tool are paid
-- A first lesson is 10 coppers: it does not wait behind the savings for a
-- class lesson (24 Dec: Bardan saving 20900 for Cleave with 2231, Gildan
-- 19000 for Pummel with 15603, never set out; Gorfay, saving nothing, did).
local CHEAP = 100

-- The primary professions by skill line: two at most to a character.
local PRIMARY = { [164] = "Blacksmithing", [165] = "Leatherworking", [171] = "Alchemy", [182] = "Herbalism",
                  [186] = "Mining", [197] = "Tailoring", [202] = "Engineering", [333] = "Enchanting",
                  [393] = "Skinning", [755] = "Jewelcrafting", [773] = "Inscription" }

-- The professions held that leave no room for the rest of a path, or nil.
local function no_room(crafts)
  local mine, held, need, others = {}, 0, 0, {}
  for _, c in ipairs(crafts) do mine[c.line] = true end
  for _, s in ipairs(wb.skills and wb.skills() or {}) do
    if PRIMARY[s.id] then
      held = held + 1
      if not mine[s.id] then others[#others + 1] = PRIMARY[s.id] end
    end
  end
  for _, c in ipairs(crafts) do
    if not has_line(c.line) then need = need + 1 end
  end
  if need > 0 and held + need > 2 then return others end
end

local function state()
  local t = memory.trades or {}
  memory.trades = t
  t.want, t.keep, t.later = t.want or {}, t.keep or {}, t.later or {}
  return t
end

local names, count = {}, -1
local function known(name)
  if wb.spell_count() ~= count then
    count, names = wb.spell_count(), {}
    for _, s in ipairs(wb.spellbook() or {}) do names[s.name] = true end
  end
  return names[name]
end

-- All we hold: obs.items stops at 64 things, and a skinner with more never
-- saw its knife, bought another and never skinned (Malfurion, 24 Dec: the same
-- in artisan.lua sent Nixwick for three picks). wb.items() has no limit.
local function carries(obs, entry)
  local all = obs.held or (wb.items and wb.items())      -- obs.held: one wb.items() a tick for every file
  if type(all) == "table" then obs.held = all end
  for _, item in ipairs(type(all) == "table" and all or obs.items or {}) do
    if item.entry == entry then return true end
  end
  return false
end

local function put_off(obs, t, key, ticks, why)
  if why then wb.log("trade: " .. key .. " put off: " .. why) end
  t.later[key], t.job = obs.tick + ticks, nil
  return false
end

-- The nearest teacher of a craft, or seller of its tool, worth the walk.
local function find(obs, craft, need, reach)
  local best, least
  local rows = need == "learn" and wb.services(PROFESSION_TRAINER, 0, 60) or need == "tool" and wb.sellers(craft.tool, 6) or {}
  for _, r in ipairs(rows) do
    local c = craft.title and wb.creature and wb.creature(r.entry)
    local right = need == "tool" or (craft.teachers and craft.teachers[wb.creature_name(r.entry) or ""]) or
                  (c and string.find(c.subname or "", craft.title, 1, true))
    if right and r.x and not (state().later[r.entry] and obs.tick < state().later[r.entry]) then
      local far = travel.distance(obs, { x = r.x, y = r.y })
      if far <= reach and (not least or far < least) then
        best, least = { entry = r.entry, map = obs.map, x = r.x, y = r.y, z = r.z }, far
      end
    end
  end
  return best
end

local function learn(obs, t, job, unit)
  local list = wb.trainer_spells()
  if not job.asked or obs.tick - job.asked > 60 then
    job.asked, job.asks = obs.tick, (job.asks or 0) + 1
    if job.asks > 3 then return put_off(obs, t, job.entry, 14400, "no lesson to be had") end
    wb.trainer(unit.guid)
    return true
  end
  if not list or list.npc ~= unit.guid or obs.tick - job.asked < 4 then return true end
  for _, s in ipairs(list.spells) do
    if s.state == "available" and s.cost <= obs.money and s.name == job.lesson then
      wb.log(string.format("learning %s for %d", s.name, s.cost))
      wb.learn(s.spell)
      job.asked = obs.tick
      return true
    end
  end
  return true
end

function M.step(obs, reach)
  local t = state()
  if not wb.services or not wb.sellers then return false end
  -- Thrall (24 Dec): no free slot for the whole path is said once, and then
  -- no going round trainers; "trade none", or a slot unlearned, ends it.
  local path = M.path()
  if path then
    local full = no_room(PATHS[path])
    if full then
      if t.full ~= path then
        t.full = path
        wb.log(string.format("trade: no free profession slot for %s (holds %s): not learning it", path, table.concat(full, ", ")))
      end
      t.job = nil
      return false
    end
    t.full = nil
  end
  for _, craft in ipairs(PATHS[path or ""] or CRAFTS) do
    local able = known(craft.spell) or has_line(craft.line)
    local tooled = not craft.tool or carries(obs, craft.tool)
    if craft.tool then
      t.want[craft.line] = able and tooled or nil
      t.keep[craft.tool] = true
    end
    if t.job and t.job.craft == craft.spell and (not t.job.lesson or t.job.need == "learn" and able or t.job.need == "tool" and tooled) then t.job = nil end
    local job = t.job
    if not job and obs.tick % 40 == 0 and not (able and tooled) and obs.level >= craft.level then
      local e = memory.errands or {}
      local need = able and "tool" or "learn"
      local f = craft.tool and wb.item(craft.tool)
      local price = f and f.buy_price or (craft.tool and 100 or 0)
      local cost = (tooled and 0 or price) + (able and 0 or 10)
      -- Repairs and the lessons of our class come first.
      if not e.broken and not e.ragged and obs.free_slots > 0 and obs.money >= cost + SPARE + (cost > CHEAP and e.owed or 0) and
         not (t.later[craft.spell] and obs.tick < t.later[craft.spell]) then
        local npc = find(obs, craft, need, math.max(reach or 0, 700))
        if npc then
          job = { craft = craft.spell, lesson = craft.lesson, need = need, entry = npc.entry, at = npc, since = obs.tick }
          t.job = job
          wb.log(string.format("trade: %s for %s at %s", need, craft.spell, wb.creature_name(npc.entry) or npc.entry))
        else
          t.later[craft.spell] = obs.tick + 480
        end
      end
    end
    if job and job.craft == craft.spell then
      if job.at.map ~= obs.map then t.job = nil return false end
      if obs.tick - job.since > 2000 then return put_off(obs, t, job.entry, 4800, "took too long") end
      local unit
      for _, u in ipairs(obs.units) do
        if u.entry == job.entry and not u.dead then unit = u break end
      end
      if not unit or unit.distance > 4.5 then
        local how = travel.to(obs, unit or job.at, unit and 4 or 6)
        if how == "stuck" then return put_off(obs, t, job.entry, 4800, "cannot get there") end
        if how == "there" and not unit then return put_off(obs, t, job.entry, 14400, "nobody there") end
        if how == "there" then wb.approach(unit.guid, 3) end
        return true
      end
      if obs.moving then wb.stop() return true end
      if job.need == "learn" then return learn(obs, t, job, unit) end
      if not job.opened or obs.tick - job.opened > 60 then
        job.opened, job.opens = obs.tick, (job.opens or 0) + 1
        if job.opens > 3 then return put_off(obs, t, job.entry, 4800, "it is not sold") end
        wb.vendor(unit.guid)
        return true
      end
      local list = wb.vendor_items()
      if list and list.npc == unit.guid and not job.bought then
        for _, item in ipairs(list.items) do
          if item.entry == craft.tool and (item.price or 0) <= obs.money then
            wb.log("buying the tool for " .. craft.spell .. " for " .. (item.price or 0))
            job.bought = obs.tick
            wb.buy(craft.tool, 1)
            return true
          end
        end
      end
      if job.bought and obs.tick - job.bought > 40 then return put_off(obs, t, job.entry, 4800, "the tool did not come") end
      return true
    end
  end
  return false
end

return M
