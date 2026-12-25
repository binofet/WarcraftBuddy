-- One line for each event of a dungeon run, for programs to read, beside the
-- "DG" lines, which are for people and may be worded anew at any time:
--   EV {"v":1,"kind":"boss","t":60.0,"fight":12,"name":"Hamhock"}
-- JSON, on one line; `t` is the DG clock. Who reads them: tools/wb_banter.py.
-- A field once written keeps its name and meaning; new ones may come at any
-- time. A changed meaning is version 2, and a word to the readers first.
--   run_start    run, instance, fresh (false: taken up after a restart)
--   run_end      run, instance, seconds, pulls, kills, bosses, deaths, wipes
--   fight_start  fight, first, size
--   fight_over   fight, seconds, hp (the leader's, 0 to 1), most, leader_died
--   boss         name, entry, fight, seen_by (when not the leader)
--   died         who, by (what was on it or within fifteen yards, if any)
--   wipe         fight
--   big_pull     expected
--   healer_dry   who
--   drinking     who (thirty yards or more behind the leader)
--   sap          ok
local M = {}
local VERSION = 1

local ESC = { ['"'] = '\\"', ["\\"] = "\\\\", ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t" }
local function value(v)
  if type(v) == "boolean" then return tostring(v) end
  if type(v) == "number" then
    if v ~= v or v == math.huge or v == -math.huge then return "null" end
    if v == math.floor(v) and math.abs(v) < 1e15 then return string.format("%.0f", v) end
    return (string.gsub(string.format("%.2f", v), "0$", ""))
  end
  return '"' .. string.gsub(string.gsub(tostring(v), '["\\\n\r\t]', ESC), "%c", " ") .. '"'
end

-- A field that is nil is left out.
function M.line(kind, t, fields)
  local keys = {}
  for k in pairs(fields or {}) do keys[#keys + 1] = k end
  table.sort(keys)
  local out = { '"v":' .. VERSION, '"kind":' .. value(kind), '"t":' .. value(tonumber(t) or 0) }
  for _, k in ipairs(keys) do out[#out + 1] = value(k) .. ":" .. value(fields[k]) end
  return "EV {" .. table.concat(out, ",") .. "}"
end

-- A character's name as the client writes it (our own words carry it small).
function M.name(who)
  if type(who) ~= "string" or who == "" then return nil end
  return string.upper(string.sub(who, 1, 1)) .. string.sub(who, 2)
end

function M.out(kind, t, fields) wb.log(M.line(kind, t, fields)) end

return M
