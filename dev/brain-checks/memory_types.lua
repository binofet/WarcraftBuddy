-- One word of `memory` holds one kind of value in the raid's files. Ossirian's rule kept a name in
-- `kept_off`, where the rule at Broodlord keeps a tick, and three tanks' policies stopped at every
-- look (25 Dec 16:54); two more such words were found by looking for them. Read from the text: what
-- is written to a word, and how it is read (memory.x.y is a table, "tick - memory.x" a number).
-- What cannot be told from the text is left out, so this finds clashes and proves none absent.
--
-- run.sh asks it of the raid's files. Of others, those which are loaded into one policy together:
--   memory_types.sh dungeon/party.lua dungeon/camp.lua classes/priest.lua
local FILES = { "raid/raid.lua", "raid/ruins.lua", "raid/mend.lua", "raid/gift.lua", "raid/raise.lua", "raid/data.lua", "raid/buffs.lua", "raid/field.lua" }
if MORE and #MORE > 0 then FILES = MORE end

local function kind(e)
  e = string.gsub(e, "^%s+", "")
  if string.find(e, "^nil%f[%W]") then return nil end
  if string.find(e, "^true%f[%W]") or string.find(e, "^false%f[%W]") then return "yes or no" end
  if string.find(e, "^{") then return "table" end
  if string.find(e, "^\"") or string.find(e, "^string%.format") or string.find(e, "^string%.lower") then return "text" end
  if string.find(e, "^[%w_]+%.guid%f[^%w_.]%s*$") or string.find(e, "^[%w_]+%.guid%f[^%w_.]%s+[%a]") and not string.find(e, "^%S+%s+and%f[%W]") then return "text" end
  if string.find(e, "^obs%.tick%f[^%w_]") or string.find(e, "^obs%.time%f[^%w_]") or string.find(e, "^%-?%d") or string.find(e, "^math%.") then return "number" end
end
-- The values of "a, b = x, y", cut at commas outside brackets and quotes.
local function parts(s)
  local out, depth, from, quote = {}, 0, 1, nil
  for i = 1, #s do
    local c = string.sub(s, i, i)
    if quote then if c == quote then quote = nil end
    elseif c == "\"" then quote = c
    elseif c == "(" or c == "{" or c == "[" then depth = depth + 1
    elseif c == ")" or c == "}" or c == "]" then depth = depth - 1 if depth < 0 then out[#out + 1] = string.sub(s, from, i - 1) return out end
    elseif c == "," and depth == 0 then out[#out + 1] = string.sub(s, from, i - 1) from = i + 1 end
  end
  out[#out + 1] = string.sub(s, from)
  return out
end
local function scan(text, name, words)
  local n = 0
  local function note(word, k)
    if not k then return end
    words[word] = words[word] or {}
    words[word][k] = words[word][k] or name .. ":" .. n
  end
  for line in string.gmatch(text .. "\n", "(.-)\n") do
    n = n + 1
    line = string.gsub(line, "%-%-.*", "")
    for left, right in string.gmatch(line, "%f[%w_]([%w_.]+[%w_.,%[%] ]-)%s*=%f[^=](.*)") do
      local at, values = 0, parts(right)
      -- A list of names: only those which are words of memory, each with its own value.
      for one in string.gmatch(left .. ",", "%s*([^,]-)%s*,") do
        at = at + 1
        local word = string.match(one, "memory%.([%w_]+)$")
        if word and values[at] then note(word, kind(values[at])) end
      end
    end
    local pos = 1
    while true do          -- every "memory.x = " of the line, also behind another
      local s, e, word = string.find(line, "memory%.([%w_]+)%s*=%f[^=]", pos)
      if not s then break end
      if not string.find(string.sub(line, 1, s - 1), ",%s*$") then note(word, kind(parts(string.sub(line, e + 1))[1])) end
      pos = e + 1
    end
    for word in string.gmatch(line, "memory%.([%w_]+)%.[%a_]") do note(word, "table") end
    for word in string.gmatch(line, "tick %- memory%.([%w_]+)%f[^%w_.%[]") do note(word, "number") end
    for word in string.gmatch(line, "[<>]=? %(memory%.([%w_]+) or %d") do note(word, "number") end
    -- One local taken from it and read as a table or a number on the same line or the next is not followed.
  end
end
local function clashes(words)
  local out = {}
  for word, kinds in pairs(words) do
    local list = {}
    for k, where in pairs(kinds) do list[#list + 1] = k .. " " .. where end
    if #list > 1 then table.sort(list) out[#out + 1] = word .. ": " .. table.concat(list, ", ") end
  end
  table.sort(out)
  return out
end

local bad = 0
local function expect(ok, what, got) if not ok then bad = bad + 1 print("WRONG", what, tostring(got)) end end
-- It finds each of the three that were, and lets alone what is right.
local function found(text) local w = {} scan(text, "t", w) return table.concat(clashes(w), "; ") end
expect(found("memory.a = obs.tick\nif x then memory.a = boss.guid how.say(1) end") ~= "", "a tick and a name", found("memory.a = obs.tick\nif x then memory.a = boss.guid how.say(1) end"))
expect(found("memory.b = { guid = 1 }\nif n > (memory.b or 0) then memory.b = n end") ~= "", "a table read as a number")
expect(found("memory.c = true\nif memory.c.at then return end") ~= "", "a yes read as a table")
expect(found("memory.d, memory.e = obs.tick, boss.guid\nmemory.d = 3 memory.e = nil\nif obs.tick - memory.d > 4 then end") == "", "two words in one line are told apart", found("memory.d, memory.e = obs.tick, boss.guid\nmemory.d = 3 memory.e = nil\nif obs.tick - memory.d > 4 then end"))
expect(found("memory.f[boss.guid], memory.g, memory.h = best, true, obs.tick\nif obs.tick - memory.h < 4 then end") == "", "a name with an index counts as one of the list")
local words, read = {}, 0
for _, name in ipairs(FILES) do
  local text = source(BRAINS .. "/" .. name)
  if text then read = read + 1 scan(text, name, words) end
end
expect(read == #FILES, "every file named is read", read .. " of " .. #FILES)
local n = 0
for _ in pairs(words) do n = n + 1 end
expect(n > 0, "and their words", n)
print(read .. " files, " .. n .. " words of memory whose kind can be told")
for _, line in ipairs(clashes(words)) do expect(false, "one word of memory, two kinds", line) end
if bad > 0 then error(bad .. " wrong") end
