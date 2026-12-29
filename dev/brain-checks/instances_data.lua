-- The instance table: every entry has a map, a door and meet outside, an exit
-- and stops, each stop a place and a boss or a task; no boss twice. And the
-- two added for the parties' next level (2026-12-23) are there, on their maps.
local data = assert(loadfile(BRAINS .. "/dungeon/instances.lua"))()
local bad = 0
local function expect(ok, what, got) print(ok and "ok   " or "WRONG", what, ok and "" or tostring(got)) if not ok then bad = bad + 1 end end
local function place(p) return type(p) == "table" and type(p.x) == "number" and type(p.y) == "number" and type(p.z) == "number" end

local wrong = {}
for key, i in pairs(data.instances) do
  local seen = {}
  if type(i.map) ~= "number" or not i.name then wrong[#wrong + 1] = key .. ": no map or name" end
  if not (i.outside and type(i.outside.map) == "number" and place(i.outside.door) and place(i.outside.meet)) then wrong[#wrong + 1] = key .. ": outside" end
  if not place(i.exit) then wrong[#wrong + 1] = key .. ": exit" end
  if type(i.stops) ~= "table" or #i.stops == 0 then wrong[#wrong + 1] = key .. ": no stops" end
  for n, s in ipairs(i.stops or {}) do
    if not place(s) then wrong[#wrong + 1] = key .. " stop " .. n .. ": no place" end
    if s.boss then
      if seen[s.boss] then wrong[#wrong + 1] = key .. " stop " .. n .. ": boss twice" end
      seen[s.boss] = true
    end
  end
end
expect(#wrong == 0, "every instance has a map, door, meet, exit and placed stops; no boss twice", table.concat(wrong, "; "))

-- The main gate of Stratholme had no Malor until 2026-12-26: no full clear.
do
  local at = {}
  for i, st in ipairs(data.instances.strat.stops) do at[st.boss or 0] = i end
  expect(at[11032] and at[11032] == at[10808] + 1 and at[11032] < at[10997] and not data.instances.strat.without, "Stratholme, the main gate: Malor after Timmy, nobody left out", at[11032])
end

-- Gnomeregan had no Grubbis until 2026-12-26.
do
  local g = data.instances.gnomer
  local n = #g.stops
  expect(g.stops[n].boss == 7361 and g.stops[n - 1].talk == 7998 and g.stops[n - 1].till == 7361 and #(g.stops[n - 1].blasts or {}) == 2 and not g.without,
         "Gnomeregan: Emi's charges, then Grubbis, last; nobody left out", n)
end

local rfk, stocks = data.instances.rfk, data.instances.stocks
expect(rfk and rfk.map == 47 and rfk.outside.map == 1 and #rfk.stops == 6 and rfk.stops[6].boss == 4421,
       "Razorfen Kraul: map 47, door in Kalimdor, six bosses ending with Charlga Razorflank", rfk and #rfk.stops)
expect(stocks and stocks.map == 34 and stocks.outside.map == 0 and #stocks.stops == 5 and stocks.stops[1].boss == 1696,
       "the Stockade: map 34, door in Stormwind, five bosses from Targorr the Dread", stocks and #stocks.stops)
local lib = data.instances.smlib
expect(lib and lib.map == 189 and lib.outside.map == 0 and not lib.outside.unchecked and math.abs(lib.outside.door.x - 2859.7) < 0.1 and math.abs(lib.exit.x - 253.6) < 0.1 and
       #lib.stops == 3 and lib.stops[1].boss == 3974 and lib.stops[2].boss == 6487 and lib.outside.door.x ~= data.instances.smgy.outside.door.x,
       "the Scarlet Monastery's Library: a wing of its own on map 189, its own door, Houndmaster Loksey and Arcanist Doan", lib and #lib.stops)
-- The Scarlet Key from Doan's Strongbox is the Library's last stop, after
-- Doan; the Armory is a wing of its own behind the door that wants it.
local key = lib and lib.stops[3]
expect(key and key.take == 7146 and key.from == 103821 and not key.boss and math.abs(key.x - lib.stops[2].x) < 20,
       "the Library's last stop: the Scarlet Key taken from Doan's Strongbox, in his room", key and key.take)
local arm = data.instances.smarm
expect(arm and arm.map == 189 and arm.outside.map == 0 and math.abs(arm.outside.door.x - 2878.0) < 0.1 and math.abs(arm.exit.x - 1608.7) < 0.1 and
       #arm.stops == 1 and arm.stops[1].boss == 3975 and arm.outside.door.x ~= lib.outside.door.x and arm.levels[1] == 32,
       "the Scarlet Monastery's Armory: a wing of its own, its own door and exit, Herod", arm and #arm.stops)
local cath = data.instances.smcath
expect(cath and cath.map == 189 and cath.outside.map == 0 and math.abs(cath.outside.door.x - 2925.2) < 0.1 and math.abs(cath.exit.y - 1308.1) < 0.1 and
       #cath.stops == 8 and cath.stops[5].boss == 4542 and cath.stops[7].boss == 3976 and cath.stops[8].boss == 3977 and cath.levels[1] == 36 and
       cath.outside.door.x ~= arm.outside.door.x and cath.outside.door.y ~= data.instances.smgy.outside.door.y,
       "the Scarlet Monastery's Cathedral: a wing of its own, the aisles, Fairbanks, then Mograine before Whitemane", cath and #cath.stops)
local gy = data.instances.smgy
expect(gy and gy.map == 189 and gy.outside.map == 0 and not gy.outside.unchecked and math.abs(gy.outside.door.x - 2924.4) < 0.1 and math.abs(gy.exit.y - 1040.1) < 0.1 and #gy.stops == 5 and gy.stops[1].boss == 3983 and gy.stops[5].boss == 4543,
       "the Scarlet Monastery's Graveyard: a wing of its own on map 189, Interrogator Vishas to Bloodmage Thalnos", gy and #gy.stops)
local sfk = data.instances.sfk
expect(sfk and sfk.map == 33 and sfk.outside.map == 0 and #sfk.stops == 9 and sfk.stops[2].talk == 3849 and sfk.stops[2].opens == 18895,
       "Shadowfang Keep: map 33, Rethilgore, then Adamant opens the courtyard, eight bosses", sfk and #sfk.stops)
-- Each side has its own prisoner there, who opens the same door.
for race, who in pairs({ [2] = 3849, [1] = 3850 }) do
  local row = assert(loadfile(BRAINS .. "/dungeon/instances.lua"))().instances.sfk
  assert(loadfile(BRAINS .. "/dungeon/pieces.lua"))().sides({ race = race }, row)
  expect(#row.stops == 9 and row.stops[2].talk == who and row.stops[2].opens == 18895 and row.stops[3].boss == 3886, "Shadowfang Keep, race " .. race .. ": its own prisoner opens the door", row.stops[2].talk)
end
-- Razorfen Downs: the gong before the boss it brings. Maraudon: eight bosses.
local rfd, mara = data.instances.rfd, data.instances.mara
expect(rfd and rfd.map == 129 and rfd.outside.map == 1 and not rfd.side and rfd.levels[1] == 37 and #rfd.stops == 5 and rfd.stops[1].click == 148917 and
       rfd.stops[1].brings == rfd.stops[2].boss and rfd.stops[2].boss == 7355 and rfd.stops[5].boss == 7358, "Razorfen Downs: map 129, the gong, Tuten'kash, to Amnennar", rfd and #rfd.stops)
expect(mara and mara.map == 349 and mara.outside.map == 1 and not mara.side and mara.levels[1] == 45 and #mara.stops == 9 and mara.stops[1].stills and mara.stops[2].boss == 13282 and mara.stops[9].boss == 12201,
       "Maraudon: map 349, by the orange side, Noxxion to Princess Theradras", mara and #mara.stops)
-- Uldaman: each altar is a lever with its own door, before what it wakes, and
-- a door that opens on a death names one that dies on the way there.
local ul = data.instances.ulda
expect(ul and ul.map == 70 and ul.outside.map == 0 and not ul.side and ul.levels[1] == 36 and #ul.stops == 13 and ul.stops[5].boss == 6910 and
       ul.stops[11].click == 130511 and ul.stops[11].opens == 124367 and ul.opened_by[124367] == 4857 and
       ul.stops[12].click == 133234 and ul.stops[12].opens == 124369 and ul.stops[13].boss == 2748 and ul.opened_by[124369] == 2748,
       "Uldaman: map 70, both sides, Revelosh to Grimlok, the keepers' altar, then Archaedas's and himself", ul and #ul.stops)
expect(ul and not ul.without and ul.stops[4].take == 7740 and ul.stops[4].unless == ul.pieces[1].makes and ul.stops[6].with == ul.pieces[1].makes and
       ul.stops[6].opens == 124372 and ul.stops[7].boss == 7228, "and nobody left out: the medallion, the keystone, Ironaya", ul and tostring(ul.without))
do
  local P = assert(loadfile(BRAINS .. "/dungeon/pieces.lua"))()
  local function names(race)
    local row = { stops = {} }
    for i, s in ipairs(ul.stops) do row.stops[i] = s end
    P.sides({ race = race }, row) P.sides({ race = race }, row)
    return #row.stops, row.stops[1].boss or row.stops[1].take
  end
  local n, first = names(2)
  expect(n == 13 and first == 6906, "the Horde begins with Baelog", n .. " " .. first)
  n, first = names(1)
  expect(n == 10 and first == 7740, "the Alliance with his chest", n .. " " .. first)
end
-- The parties keep their instance until told: a reload mid-run must not
-- send a group in Wailing Caverns or the Deadmines somewhere else.
local by = {}
for _, p in ipairs(data.parties) do by[p[1]] = p.instance end
expect(by.ragdan == "wc" and by.degdan == "dm", "the parties' standing instance is unchanged (switched by input)", tostring(by.ragdan) .. " " .. tostring(by.degdan))

if bad > 0 then error("failed: " .. bad) end
