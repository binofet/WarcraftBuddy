-- For the checks: what the real client refuses, a stand-in refuses too. A board named "company-36" passed every check and
-- was refused in the game, so that nobody could call the march to the Deadmines (26 Dec).
--   local client = assert(loadfile(BRAINS .. "/../../dev/brain-checks/client/strict.lua"))()
--   post = function(b, e) board[b][me] = client.board(b, e) end      tell = function(n, t) client.tell(n, t) ... end

-- What the client takes for a board or the kept table (lua_brain.cpp, kept_write, board_path): written as text and read
-- back, so a copy, without functions or keys that are neither number nor text; at most 12 deep and so many bytes.
local function written(what, most, v)
  local size = 7
  local function take(x, depth)
    assert(depth <= 12, what .. ": the table is too deep")
    local out = {}
    size = size + 2
    for k, y in pairs(x) do
      local tk, ty = type(k), type(y)
      if (tk == "number" or tk == "string") and (ty == "number" or ty == "string" or ty == "boolean" or ty == "table") then
        size = size + #tostring(k) + 4 + (ty == "table" and 0 or #tostring(y) + (ty == "string" and 2 or 0))
        out[k] = ty == "table" and take(y, depth + 1) or y
        if ty == "boolean" then out[k] = y end
      end
    end
    return out
  end
  assert(type(v) == "table", what .. ": a table")
  local out = take(v, 0)
  assert(size <= most, what .. ": over " .. most .. " bytes")
  return out
end
local M = {}
function M.board(b, e)
  assert(type(b) == "string" and #b > 0 and #b <= 24 and not b:find("%W"), "wb.post: a board's name is letters and digits, at most 24: " .. tostring(b))
  return e ~= nil and written("wb.post", 8192, e) or nil
end
function M.kept(k) return written("wb.keep", 262144, k) end
function M.tell(name, text) assert(type(name) == "string" and type(text) == "string", "wb.tell: a name and a text") end

return M
