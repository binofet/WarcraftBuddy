-- Lua allows a file's main part 200 local names, and dungeon/party.lua
-- reached it (2026-12-25: "main function has more than 200 local
-- variables" on one more helper). run.sh hands this a copy of the brains
-- with ten more locals written into party.lua; it must still compile, so
-- that whoever takes the tenth-last makes room first: put a helper and the
-- one function that uses it in a `do ... end` block, as the file does in
-- many places.
local chunk, err = loadfile(BRAINS .. "/dungeon/party.lua")
print(chunk and "ok   " or "WRONG", "party.lua has room for ten more local names", chunk and "" or tostring(err))
if not chunk then error("failed: 1") end
