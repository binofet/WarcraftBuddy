-- A company: three to five of ours who hold the same group quest call each
-- other together, meet short of the target, fight as one, and part again.
-- (band.lua's groups are of those who happen to meet; each does its own work.)
--
--   company.look(obs)            -- true: a dungeon run began, or we wait to be put out of one: nothing else this tick. Every tick, dead or alive (life.decide): the board, the calling, the caller's part
--   company.fight(obs, engage)   -- true: a blow for the company
--   company.go(obs, walk)        -- true: on the way, waiting at the meeting place, or following the lead
--   company.on()                 -- are we in one
--   company.hunting()            -- and has its hunt begun
--   company.keeps(obs, id)       -- a quest kept in the log for one
--   company.heard(peer, text), company.invited(name)      -- from band.lua
--   company.input(text, shown)   -- the owner's word: "stay_out N" — for N minutes (at most 120)
--                                -- no board takes our name and no call is answered; a company
--                                -- that is on goes on, and all else as before
--
-- 1. The board. One who holds a quest of M.OPEN and is free for it posts itself
--    on that quest's board (wb.post) and reads the board, once in two minutes.
--    A post older than five minutes counts for nothing; one's own comes down on
--    joining, on giving up and at a load. Until enough are there each goes on
--    with its own work.
-- 2. The call. Of those within reach the one waiting longest is the caller. It
--    asks up to four, a healer and a tank first, then the nearest; each says yes
--    or no at once. Three will do if one of them can heal or take the blows, else four.
-- 3. The meeting, off the ground of the target's own: five minutes, eight from
--    far off. Whoever is not there by then is not waited for.
-- 4. The hunt. One leads (a tank, if there is one): it picks who is fought, one
--    at a time, the common ones first; the others strike what it strikes and
--    stay with it. It goes on when all are near and rested. An enemy player on
--    one of us is everybody's fight.
-- 5. The end: all have what they came for; or two deaths, or the time is up.
--    Then the group is left, and after a failure the next try is half an hour off.
--
-- A dungeon's row (`dungeon`: its key in dungeon/instances.lua) is for five, a
-- warrior with Taunt and a shield as tank and a priest among them. They meet in
-- the town before it, and the run is dungeon/chance.lua's from there to its end.
-- `also`: its other quests; one who holds any of them holds the row, and all are on
-- one board. `inside`: of these, one is worth going for though it is complete.
-- `march`: over the sea to the other side's dungeon, for whoever dares (M.dares), then home by the stone.
-- The rows below are the first ones, written by hand. Every other instance has its row from
-- dungeon/instances.lua by itself (dungeon_rows.lua), for whoever is of its levels: `unasked`, no
-- quest is needed, one with a quest is asked first, and each calls for it till it has been in once (been).
-- `side` "both": either side's fives, never mixed; `meet` is then one place a side.
--
-- Messages, all "company <word> <id> ...": call, yes, no, set, off, hunt, still, hit, here, have, out, begin.
-- Each member's role is known from the start: "tank", "healer" or "other".
-- State is in memory.company; the stay-out end (memory.company.out) is in the character's
-- store too, so it outlives a reload and a restart.
local M = {}

-- The quests open to this: the target, where it stands, where to meet, and the
-- levels that fit (under them it is too strong, over them it is done alone).
-- The meeting places are read off the published spawns: nothing hostile within 70 yd.
--
-- Numbers of the two rows for the Horde and both sides. `gather`: how long the call waits
-- for those on their way. Of 173 who came to the Deadmines' meeting, by 26 Dec, half took
-- 170 s, nine of ten 672 s, the last 1,684 s; so 2,400 s has cut off nobody yet. No limit on how far
-- (`reach`) and none on free bag places: neither is measured. What does not sell at the
-- meeting stays, and "back from" says how many places were free before and after.
local GATHER = 9600                    -- ticks
M.OPEN = {
  -- Chok'sul, elite 22, at the back of Mo'grosh Stronghold in Loch Modan; ogres
  -- of 18 to 20 stand on the last 500 yd to him, so they meet north of the gate.
  [256] = { target = 1210, name = "Chok'sul", side = "alliance", low = 18, high = 25, players = 3,
            at = { map = 0, x = -4758, y = -4189.1, z = 303.4 }, meet = { map = 0, x = -4804, y = -3711, z = 315 } },
  -- Tharil'zun, elite 24, on the west side of Stonewatch in Redridge: orcs of 20
  -- to 22 on the last 200 yd, up out of the empty valley west of it, 300 yd to
  -- him. Four at least: 11 of ours, of 22 to 30, died 13 times in fights with him,
  -- nearly always with his orcs in it (logs to 25 Dec). Not Gath'Ilzogg (169)
  -- yet: up in the keep, with some twenty orcs within 25 yd of him.
  [19] = { target = 486, name = "Tharil'zun", side = "alliance", low = 22, high = 28, players = 4,
           at = { map = 0, x = -9442.2, y = -3074.3, z = 136.7 }, meet = { map = 0, x = -9602, y = -2953, z = 66.6 } },
  -- Kel'gash the Wicked, elite 20, on a platform in Zeb'Nowa in the Ghostlands:
  -- trolls of 17 and 18 about it, two of them right under him, 13 yd lower. They
  -- meet north of the camp, 340 yd of way from him. Few of the Horde are there yet.
  [9215] = { target = 16358, name = "Kel'gash the Wicked", side = "horde", low = 18, high = 23, players = 3,
             at = { map = 530, x = 6518.6, y = -7437.8, z = 86.2 }, meet = { map = 530, x = 6551.1, y = -7186, z = 75.2 } },
  -- Underground Assault, in the Deadmines: one item off the second boss, each has
  -- its own. Three levels over the dungeon's lowest. They meet at Sentinel Hill's
  -- inn, 1,000 yd from the mine.
  [2040] = { dungeon = "dm", name = "the Deadmines", side = "alliance", low = 20, high = 26, players = 5,
             reach = 8000, gather = 9600, silent = 3600,
             at = { map = 0, x = -11208.3, y = 1672.5, z = 24.7 }, meet = { map = 0, x = -10653, y = 1167, z = 35 },
             -- From the east of Elwynn the short way cuts through Duskwood, ground of 28 to 32, and is
             -- refused; by Goldshire it is 340 yd longer and clear.
             via = { map = 0, x = -9465, y = 65, z = 56 } },
  -- The Stockade, in Stormwind: 253 of the Alliance's at 22 to 30 held one of its quests, and no
  -- party could choose it (26 Dec, 18:03). They meet at its door, a trader 89 yd off. The quests are
  -- given from 22 on; 30 is the dungeon's own highest (instances.lua). The four with a head or a hand
  -- off a boss: each has its own (published items). The two others may take a second run: 387 wants 10
  -- of 13 prisoners, 8 of 12 convicts and 8 of 10 insurgents, of which 11, 9 and 8 stand within 30 yd
  -- of the way by the bosses; a bandana (388) is one of the five's, ten to each who wants them.
  [386] = { dungeon = "stocks", name = "the Stockade", side = "alliance", low = 22, high = 30, players = 5,
            also = { [377] = true, [378] = true, [387] = true, [388] = true, [391] = true },
            reach = math.huge, gather = GATHER, silent = 3600,
            at = { map = 0, x = -8761.8, y = 848.6, z = 87.8 }, meet = { map = 0, x = -8764.8, y = 846.1, z = 87.5 } },
  -- The Scarlet Library, for the Alliance: 1050 asks for a book that lies open in its first gallery
  -- (object 19284), and each takes its own. Of the newcomers of 29 to 39, its own levels (instances.lua),
  -- 99 held it on 28 Dec, 05:40, 83 of them on this side of the sea. The five meets at Southshore's inn,
  -- traders and a smith within 50 yd, and walks the 4,650 yd our own five walks to that door, west about
  -- the Undercity. Not 1053: its four bosses stand in three wings, two of them behind the Scarlet Key.
  [1050] = { dungeon = "smlib", name = "the Scarlet Library", side = "alliance", low = 29, high = 39, players = 5,
             mends = true, reach = math.huge, gather = GATHER, silent = 3600, wary = "alliance",
             at = { map = 0, x = 2859.7, y = -824.9, z = 160.3 }, meet = { map = 0, x = -857.1, y = -570.8, z = 11.2 } },
  -- And for the Horde: 1049 asks for the book in the next gallery (object 19283), each takes its own.
  -- Of its newcomers of 29 to 39, 191 held it on 28 Dec, 05:40, 183 of them in Kalimdor: so they meet at the
  -- inn in Orgrimmar, a trader 11 yd off, and go over by the zeppelin (dungeon/crossing.lua).
  [1049] = { dungeon = "smlib", name = "the Scarlet Library", side = "horde", low = 29, high = 39, players = 5,
             mends = true, reach = math.huge, gather = GATHER, silent = 3600,
             at = { map = 0, x = 2859.7, y = -824.9, z = 160.3 }, meet = { map = 1, x = 1633.9, y = -4439.4, z = 15.8 } },
  -- Ragefire Chasm, under Orgrimmar: for 13 to 18, but few newcomers are so low any
  -- more, and a hundred of 19 to 22 hold its quests (26 Dec). They meet at its door
  -- in the Cleft of Shadow, a trader 69 yd off. The lost satchel (5722) is complete
  -- the moment it is taken: who takes it lies inside.
  -- `helpers`: guests may be older, to the highest level of the Horde's next dungeon (962, below). Its creatures are
  -- of 13 to 16 and give nothing above 22, but those born later have nobody of their own age: Korvash, 16, stood here
  -- alone for twelve hours, when of 848 of the Horde four were of 15 to 22, two of them over the sea, and 43 of 23 to
  -- 25 (28 Dec, 05:33). A tank and a healer may be of any age: of 155 warriors two were under 27.
  [5723] = { dungeon = "rfc", name = "Ragefire Chasm", side = "horde", low = 15, high = 22, helpers = 25, players = 5,
             also = { [5722] = true, [5725] = true, [5728] = true, [5761] = true }, inside = { [5722] = true },
             reach = math.huge, gather = GATHER, silent = 3600,
             at = { map = 1, x = 1818, y = -4427, z = -18 }, meet = { map = 1, x = 1813.5, y = -4418.6, z = -18.6 } },
  -- The Wailing Caverns, in the Barrens: both sides go (the owner, 26 Dec), each five
  -- of one side. The Horde meets at the Crossroads' inn, 560 yd from the door, the
  -- Alliance at Ratchet's. 962 and 914 are the Horde's, the rest anybody's. `wary`: a guest of
  -- this side comes only by a way fit for its level, as Ratchet lies in the Horde's country.
  [962] = { dungeon = "wc", name = "the Wailing Caverns", side = "both", low = 20, high = 25, players = 5,
            also = { [914] = true, [959] = true, [1486] = true, [1487] = true, [1491] = true },
            reach = math.huge, gather = GATHER, silent = 3600, wary = "alliance",
            at = { map = 1, x = -740.1, y = -2214.2, z = 16.1 },
            meet = { horde = { map = 1, x = -407.1, y = -2645.2, z = 96.3 }, alliance = { map = 1, x = -1050, y = -3664.8, z = 24 } } },
  -- Razorfen Kraul, in the south of the Barrens, both sides, each five of one side. 28: a five of
  -- ours cleared it whole at 28 and 29 without a death (26 Dec, 18:00 to 19:36); 38 is its own highest
  -- (instances.lua). Of the newcomers at these levels (28 Dec, 05:40) 173 of the Horde held 1102, all but
  -- one on Kalimdor, and none of the Alliance 1101. Both want what Charlga, the last boss, carries, and
  -- each has its own; 1109 (bats) and 1142 (a pendant, one in ten) fall on the way. Not 1221: tubers
  -- only a gopher digs up. The Horde meets by the inn of Camp Taurajo, a trader 41 yd off, 2,290 yd of
  -- way from the door; the Alliance at Ratchet's, the way our own five walks to it.
  [1102] = { dungeon = "rfk", name = "Razorfen Kraul", side = "both", low = 28, high = 38, players = 5,
             also = { [1101] = true, [1109] = true, [1142] = true },
             mends = true, reach = math.huge, gather = GATHER, silent = 3600, wary = "alliance",
             at = { map = 1, x = -4456.7, y = -1656, z = 86.1 },
             meet = { horde = { map = 1, x = -2376.9, y = -1985.1, z = 97.7 }, alliance = { map = 1, x = -1050, y = -3664.8, z = 24 } } },
  -- And how the Alliance's five get there: `journey` (abroad.lua) is no run but the way to
  -- Ratchet, together from the Stormwind pier. For whoever fits and has none of our own side's
  -- dungeon quests to do; 959 is the one all can take there at once. A level under the Caverns'
  -- highest, as some is gained on the way.
  [959] = { dungeon = "wc", journey = true, name = "the journey to Ratchet", side = "alliance", low = 20, high = 24, players = 5,
            reach = math.huge, gather = GATHER, silent = 3600,
            -- `fish`: yards to a fishing teacher and a seller of poles; the caller passes the wait with
            -- a line (pass_time). From this pier Arnold Leland 584, Catherine Leland 586 (published
            -- spawns). The pier takes a line wherever one can stand on it; the meetings in Ratchet and
            -- at Sentinel Hill have no water or no teacher near (wb.water, spawns, 26 Dec).
            fish = 650,
            at = { map = 0, x = -8650.2, y = 1331, z = 5.6 }, meet = { map = 0, x = -8650.2, y = 1331, z = 5.6 } },
  -- Gnomeregan, for the Alliance: of its newcomers of 24 to 34, the dungeon's own levels (instances.lua), 422
  -- held one of these three on 28 Dec, 05:40, 350 of them on this side of the sea; no other dungeon had
  -- so many. 2924 is twelve pieces out of machines all over it (object 142344, 47 of them), 2928 falls off
  -- most of what is killed, 2929 is its last boss. The five meets at the inn of Kharanos, a smith and
  -- traders within 40 yd, and goes down by the lift (dungeon/by_lift.lua). Not 2922, 2926 and 2930,
  -- which want a robot outside, a flask filled and a card punched.
  [2924] = { dungeon = "gnomer", name = "Gnomeregan", side = "alliance", low = 24, high = 34, players = 5,
             also = { [2928] = true, [2929] = true },
             reach = math.huge, gather = GATHER, silent = 3600, wary = "alliance",
             at = { map = 0, x = -5161.3, y = 939.6, z = 258.3 }, meet = { map = 0, x = -5601, y = -531, z = 399.9 } },
  -- The Horde's march to the Deadmines (the owner, 26 Dec: any of them may decide to go, as a rite of
  -- passage). `march`: no quest, so the key is minus the mine's map; who goes is M.dares. From the inn
  -- in Orgrimmar, a trader 11 yd off, dungeon/crossing.lua takes the five over the sea. Husdan's five
  -- did it at 24 (26 Dec, 09:15 to 12:35), but not unaided: after lost fights with players at the mine
  -- their ghosts were freed by hand, twice. The ground nobody of 24 can fight on is crossed undressed,
  -- those who fought them at the mine were 20 to 25, and of the Alliance's that went in at 20
  -- 80 of 103 finished: so the levels are the other side's. `proven`: more than one five at a time.
  [-36] = { dungeon = "dm", march = true, proven = false, name = "the march to the Deadmines", side = "horde", low = 20, high = 26, players = 5,
            reach = math.huge, gather = GATHER, silent = 3600,
            at = { map = 0, x = -11208.3, y = 1672.5, z = 24.7 }, meet = { map = 1, x = 1633.9, y = -4439.4, z = 15.8 } },
}
local rows = include("dungeon_rows")
rows.add(M.OPEN)
-- Only under a policy that calls M.sign in a run (horde.lua): the residents have this file too.
M.marches = false
-- How soon they dare: with 1, one of ordinary courage goes once it has seen as many bosses fall as the
-- mine has. Twice this, half as many. To be tuned; nothing is measured by it.
M.DARING = 1

local LOOK, FRESH = 480, 300          -- ticks between looks at a board; seconds a post counts
local REACH, FAR_OFF = 2500, 1200     -- yards to the meeting place; from here on it is "far"
local MOST = 5
local SOON, LATE = 1200, 1920         -- ticks to be at the meeting place: five minutes, eight
local HUNT = 6000                     -- and for the hunt itself: 25 minutes, half a camp to get through
local REST = 7200                     -- after a failure, half an hour
local REST_LATE = 2400                -- for one who was only late, ten minutes
local ASTRAY, AWAY = 720, 80          -- alive but over 80 yd from the lead for three minutes: let go
local ANSWERS = 16                    -- ticks the caller waits for yes and no
local SILENT = 720                    -- nothing from the caller for three minutes: it is gone (a restart takes half a minute)
local DEATHS = 2
local HERE, WITH = 15, 12             -- yards: at the meeting place; beside the lead
local TOGETHER = 30                   -- all this near before a new fight
local ALLIANCE = { [1] = true, [3] = true, [4] = true, [7] = true, [11] = true }
local DRINKS = { [5] = true, [7] = true, [8] = true, [9] = true, [11] = true }     -- who goes into a dungeon with water only
local CLOTH = { [5] = true, [8] = true, [9] = true }

local function flat(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
local function me() return string.lower(wb.name or "") end
local function store()
  if type(memory.company) ~= "table" then memory.company = {} end
  local c = memory.company
  if type(c.inbox) ~= "table" then c.inbox = {} end
  if type(c.since) ~= "table" then c.since = {} end
  return c
end
-- A board's name is letters and digits only: the march's own number is below nought (-36: "companyn36").
local function board_id(id) return id < 0 and "n" .. -id or id end
local function board(id) return "company" .. board_id(id) end
local function role(class) return class == 5 and "healer" or (class == 1 or class == 2) and "tank" or "other" end
M.role = role
-- In a dungeon only a warrior is the tank.
local function part(w, class) return w.dungeon and class == 2 and "other" or role(class) end
-- `mends` in a row: with no priest a druid, shaman or paladin heals that five. (28 Dec, 11:47: of 295 who waited for
-- the Kraul 2 were priests, 27 druids, 40 shamans and 39 paladins; of the 203 of the Horde for the Library none was
-- a priest.) Who has learned these: the long heal, the quick one, and the raise. All are taught by level 20
-- (trainer_spell). Of thirty looked at that day, of 27 to 35, all had the heals, most at the rank of their level or
-- one below; every shaman and druid had the raise, of the ten paladins two.
local MENDERS = { [2] = { "Holy Light", "Flash of Light", "Redemption" }, [7] = { "Healing Wave", "Lesser Healing Wave", "Ancestral Spirit" },
                  [11] = { "Healing Touch", "Regrowth", "Revive" } }
local function mends(obs, w)
  local needs = w.mends and MENDERS[obs.class]
  if not needs or include("water").stock(obs) < 5 then return nil end       -- (unfit's own measure for who drinks; a paladin is not asked there)
  local has = {}
  for _, s in ipairs(wb.spellbook and wb.spellbook() or {}) do has[s.name or ""] = true end
  for _, name in ipairs(needs) do if not has[name] then return nil end end
  return true
end
-- The caller's: who heals the five. A priest, if one is among them; else the one named already; else one who can.
local function appoint(co, w)
  if not w.mends then return end
  local priest, now, first = false, nil, nil
  for name, m in pairs(co.members) do
    if not m.out then
      if m.class == 5 then priest = true
      elseif m.mends and m.role == "healer" then now = name
      elseif m.mends and (not first or name < first) then first = name end
    end
  end
  local who = not priest and (now or first) or nil
  for name, m in pairs(co.members) do if m.mends and m.class ~= 5 then m.role = name == who and "healer" or "other" end end
  if who and who ~= now then wb.log("company: no priest, " .. who .. " heals") end
end

-- A company with its shape whole; one from an older policy is let go.
local function mine()
  local co = store().co
  if type(co) == "table" and M.OPEN[co.quest] and type(co.members) == "table" and co.caller and co.phase and co.till then return co end
  store().co = nil
end
local inside                                         -- since which tick we stand in a dungeon with no run on (M.look)
function M.on() return mine() ~= nil or inside ~= nil end
-- On the hunt: the target is not kept off, though alone we would (life.lua). On the way to the meeting it is.
function M.hunting() local co = mine() return co ~= nil and co.phase == "hunt" end

local function side_of(obs) return ALLIANCE[obs.race] and "alliance" or "horde" end
local function meet(w, obs)
  if w.land then return rows.meet(w, side_of(obs), obs) end
  return w.meet.map and w.meet or w.meet[side_of(obs)]
end
M.meet = meet

-- Does it want to go on a march? By its own record (lineage.lua): the bosses it has seen fall, counted
-- by its courage, against those the dungeon has. Won once, never again; lost, not before the next level.
-- Without genes of its own (all but heirs) its courage is the ordinary one.
local function courage()
  local g = include("genes")
  for _, gene in ipairs(g.GENES or {}) do
    if gene[1] == "courage" then return (memory.genes and tonumber(memory.genes.courage) or gene[2]) / gene[2] end
  end
  return 1
end
function M.dares(obs, w)
  if not M.marches or w.side ~= side_of(obs) then return false end
  local life = include("lineage").record()
  local deeds = type(life) == "table" and type(life.record) == "table" and life.record.deeds
  if type(deeds) ~= "table" then return false end
  local seen, there = 0, 0
  for _, d in ipairs(deeds) do
    if d.kind == "boss" then seen = seen + 1
    elseif d.kind == "march" and d.what == w.name and (d.won or (tonumber(d.level) or 0) >= obs.level) then return false end
  end
  local row = (include("dungeon/instances").instances or {})[w.dungeon]
  for _, stop in ipairs(row and row.stops or {}) do if stop.boss then there = there + 1 end end
  return there > 0 and seen * courage() * M.DARING >= there
end

-- Has it been inside this dungeon with a five: true; or our level when one did not get in, and not
-- before the next is it tried again. Kept over a restart (wb.keep, `been`).
local function been(key)
  local c = store()
  if type(c.been) ~= "table" then
    local k = wb.kept and wb.kept()
    c.been = type(k) == "table" and type(k.been) == "table" and k.been or {}
  end
  return c.been[key]
end
local function was_in(key, how)
  if been(key) == true then return end
  store().been[key] = how
  local k = wb.keep and wb.kept and wb.kept()
  if type(k) == "table" then k.been = store().been wb.keep(k) end
end

local function has_key(obs, w)
  if not w.key then return true end
  for _, i in ipairs(obs.items or {}) do if i.entry == w.key then return true end end
  return false
end

-- The quest of a row that we hold; of several, one there is still work for.
local function held(obs, id)
  local w, any = M.OPEN[id], nil
  if w and w.journey then                            -- no quest: whoever would go
    local co = store().co
    return (type(co) == "table" and co.quest == id or w.side == side_of(obs) and include("abroad").wanted(obs)) and { id = id } or nil
  end
  if w and w.march then
    local co = store().co
    return (type(co) == "table" and co.quest == id or M.dares(obs, w)) and { id = id } or nil
  end
  for _, quest in ipairs(obs.quests or {}) do
    if quest.id == id or w and w.also and w.also[quest.id] then
      if not (w and w.also) or not quest.failed and (not quest.complete or w.inside and w.inside[quest.id]) then return quest end
      any = any or quest
    end
  end
  if w and w.unasked and (w.side == "both" or w.side == side_of(obs)) and been(w.dungeon) ~= true and been(w.dungeon) ~= obs.level and has_key(obs, w) then return { id = id, unasked = true } end
  return any
end
-- Held for a company that is not written yet, up to this level: Counterattack! (4021, Horde), whose waves
-- a holder can start again by a word to Regthar Deathgate. Two of the first six had dropped it (25 Dec).
local LATER = { [4021] = { high = 24 } }
function M.keeps(obs, id)
  local w = M.OPEN[id] or LATER[id]
  if w and not w.journey and not w.march then return obs.level <= w.high end
  for _, row in pairs(M.OPEN) do                    -- (several places of the log: only while the level fits)
    if not row.journey and row.also and row.also[id] then return obs.level >= row.low and obs.level <= row.high end
  end
  return false
end

-- Shields a trader always has, the best first: { item, level it asks, copper }. From the
-- published vendor and item tables; those in limited stock are left out.
local SHIELDS = { { 2446, 22, 6182 }, { 17192, 19, 4820 }, { 2445, 17, 3433 }, { 17188, 14, 2447 }, { 1202, 12, 1839 }, { 17187, 9, 1161 },
                  { 1201, 5, 473 }, { 2376, 5, 448 }, { 17185, 3, 260 }, { 17186, 3, 260 }, { 1200, 1, 82 }, { 2129, 1, 77 },
                  { 17183, 1, 36 }, { 17184, 1, 36 } }

-- The nearest trader with a shield we can wear and pay, and there the best of those. One who
-- failed us is not asked again before our next level (c.shieldless).
local function shield_shop(obs, c)
  local best
  local not_there = type(c.shieldless) == "table" and c.shieldless or {}
  for _, s in ipairs(SHIELDS) do
    if s[2] <= obs.level and s[3] <= (obs.money or 0) then
      for _, r in ipairs(wb.sellers and wb.sellers(s[1]) or {}) do
        local d = r.x and not_there[r.entry] ~= obs.level and flat(obs, r)
        if d and (not best or d < best.d - 1) then best = { item = s[1], price = s[3], entry = r.entry, map = obs.map, x = r.x, y = r.y, z = r.z, d = d } end
      end
    end
  end
  return best
end

-- Anything the trader at the door would take.
local function to_sell(obs)
  local junk = include("errands").junk
  local keep = include("quest").keep(obs)
  for _, item in ipairs(obs.items or {}) do if junk(obs, item, keep) then return true end end
  return false
end

-- Fit for a dungeon: room in the bags or something to sell at the door, water, and a tank with
-- Taunt and a shield. Else why not. How many places are free is no reason: 54 of the first
-- 72 refused for the Wailing Caverns had 1 to 5, and 22 to 34 things to sell (26 Dec).
local function unfit(obs, w, as_guest)
  if ((obs.free_slots or 0) < 1 or memory.bags_full) and not to_sell(obs) then return "bags" end
  if DRINKS[obs.class] and include("water").stock(obs) < 5 then return "water" end
  if obs.class ~= 1 then return nil end
  local c = store()
  local taunt, shield = false, nil
  for _, s in ipairs(wb.spellbook and wb.spellbook() or {}) do taunt = taunt or s.id == 355 end
  for _, item in ipairs(wb.items and wb.items() or obs.items or {}) do
    if item.inventory_type == 14 and (not shield or item.worn) then shield = item.entry end
  end
  c.shield = shield                                  -- not for sale (quest.lua, keep)
  if not taunt then return "no Taunt" end
  if shield then return nil end
  if not as_guest and type(c.shop) ~= "table" then      -- (a guest buys none for it)
    c.shop = shield_shop(obs, c)
    if c.shop then
      wb.log(string.format("company: a shield for %s: to %s, %.0f yd, for %d of our %d", w.name,
                           wb.creature_name and wb.creature_name(c.shop.entry) or c.shop.entry, c.shop.d, c.shop.price, obs.money or 0))
    end
  end
  return "no shield"
end
-- A guest comes to a dungeon without any of its quests, whatever its class, where a five lacks one
-- (the coordinator, 27 Dec, for both sides). Of 178 of the Alliance who held the Deadmines' quest that
-- morning, and of 342 with one of the Stockade's, 0 and 4 were warriors: no tank, no five.
local function guest(w) return w.dungeon ~= nil and not w.journey and not w.march end
-- Too old to go for itself, but not to help (`helpers`): a guest, whatever quest of it is still held.
local function helps(w, class, level) return w.helpers ~= nil and level > w.high and (level <= w.helpers or part(w, class) ~= "other") end
local function elder(obs, w) return helps(w, obs.class, obs.level) end

-- On a march: said on a board of its own, once a minute, by the caller while the five gather and by
-- each of them from the start until home. Until a five has been there and back won, one at a time.
local SIGN = 240
local function march_board(w) return "march" .. w.dungeon end
local function sign(obs, w, entry)
  local c = store()
  if not entry and type(c.signed) == "number" and obs.tick >= c.signed and obs.tick - c.signed < SIGN then return end
  c.signed = obs.tick
  -- Since when we are at it: of two fives called together or nearly so, the one called first goes.
  local co = c.co
  wb.post(march_board(w), entry or { time = obs.time, since = co and obs.time - (obs.tick - co.at) / 4 or nil })
end
-- Carried by a flight the caller still signs: Rusgor flew to Orgrimmar for 306 s, its sign was 308 s old
-- and counts for 300, and a second five was called over it (26 Dec, 15:16).
function M.aloft(obs)
  local co = store().co
  local w = co and co.caller == me() and M.OPEN[co.quest]
  if w and w.march and wb.post and type(obs.time) == "number" then sign(obs, w) end
end
-- Another five for this march that is under way, or was called before ours.
local function before_us(obs, w, co, but)
  if w.proven then return nil end
  local ours, first = obs.time - (obs.tick - co.at) / 4, nil
  for _, name in ipairs(wb.posters(march_board(w)) or {}) do
    local e = name ~= me() and not (but and but[name]) and wb.posted(march_board(w), name)
    if type(e) == "table" then
      if e.back then return nil end
      if type(e.time) == "number" and obs.time - e.time < FRESH and obs.time - e.time > -5 and
         (type(e.since) ~= "number" or e.since < ours - 1 or math.abs(e.since - ours) <= 1 and name < co.caller) then first = first or name end
    end
  end
  return first
end
-- How many others are at it now, and has anybody been there and back. `but`: names that do not count.
local function marching(obs, w, but)
  local n, back = 0, false
  for _, name in ipairs(wb.posters(march_board(w)) or {}) do
    local e = name ~= me() and not (but and but[name]) and wb.posted(march_board(w), name)
    if type(e) == "table" then
      if e.back then back = true
      elseif type(e.time) == "number" and obs.time - e.time < FRESH and obs.time - e.time > -5 then n = n + 1 end
    end
  end
  return n, back
end
local function taken(obs, w, but)
  local n, back = marching(obs, w, but)
  return n > 0 and not back and not w.proven
end

-- Free to be called: well, and with no trip of its own under way. `peer`: who calls us.
-- For a march: the way to the meeting, asked before we stand on the board or say yes. Lixmir (22), in
-- Ashenvale, called the first five for the Deadmines, was refused the way to Orgrimmar over ground of 32
-- by travel.lua, and all five parted after 17 s (26 Dec, 15:08); so was Birhil a minute later. nil: it is
-- fair, or a flight leads there; else why not, or "planning". Only the first way is judged: one round the
-- bad ground may be fair, and is not looked for. The answer holds as long as a rest does.
local function no_way(obs, w, at)
  local travel, c = include("travel"), store()
  if not (wb.path and travel.hottest) or flat(obs, at) <= HERE or travel.reaches and travel.reaches(obs, at) then return nil end
  local a = c.way
  if type(a) == "table" and a.name == w.name and a.level == obs.level and obs.tick >= a.at and obs.tick - a.at < REST then return a.why end
  local way, no = wb.path(at.x, at.y, at.z)
  if not way and type(no) == "string" and string.find(no, "planning", 1, true) then return "planning" end
  local why
  if way then
    local x, y, high = travel.hottest(obs, way.points, at)
    if x then why = string.format("the way to the meeting crosses ground of level %d at %.0f %.0f", high, x, y) end
  else
    why = "no way to the meeting: " .. tostring(no)
  end
  c.way = { name = w.name, level = obs.level, at = obs.tick, why = why }
  return why
end

local function free(obs, id, peer)
  local w, quest = M.OPEN[id], held(obs, id)
  if elder(obs, w) then quest = nil end
  local as_guest = not quest
  if as_guest and not guest(w) then return false end
  quest = quest or {}
  if quest.complete and not (w.inside and w.inside[quest.id]) or quest.failed or obs.level < w.low or obs.level > w.high and not elder(obs, w) then return false end
  local at = (w.side == "both" or w.side == side_of(obs)) and meet(w, obs)
  if not at or obs.map ~= at.map or flat(obs, at) > (w.reach or REACH) then return false end
  if w.land and (not quest.id or quest.unasked) and been(w.dungeon) == obs.level then return false end
  if obs.dead or obs.ghost or obs.in_combat or mine() then return false end
  local life, quests, errands = memory.life or {}, memory.quest or {}, memory.errands or {}
  if life.ride or life.landed or life.leave or life.leaving or quests.trip or errands.broken or errands.ragged or (memory.travel and memory.travel.sail) then return false end
  if type(memory.mount) == "table" and memory.mount.trip or errands.far then return false end       -- (far: over the sea for lessons)
  if not w.dungeon and ((obs.free_slots or 0) < 1 or memory.bags_full) then return false end
  for _, a in ipairs(obs.auras or {}) do if a.spell == 15007 then return false end end       -- Resurrection Sickness
  if type(memory.over_sea) == "table" and memory.over_sea.list then return false end      -- over the sea with quests to hand in (over_sea.lua, on)
  if include("outland").on() then return false end        -- on the way through the Dark Portal
  if w.journey and include("abroad").taken(obs, w.dungeon) then return false end
  if w.march and taken(obs, w, peer and { [peer] = true }) then return false end
  local rest = store().rest
  if type(rest) == "number" and obs.tick < rest and obs.tick >= rest - REST then return false end
  local why = w.dungeon and unfit(obs, w, as_guest) or (w.march or (as_guest or quest.unasked) and w.wary == side_of(obs)) and no_way(obs, w, at)
  if not why then return true end
  if why == "planning" or as_guest then return false end         -- known at the next look; a guest is not missed
  local c = store()                                  -- said once an hour: who could go but for this
  if not (type(c.unfit) == "number" and obs.tick >= c.unfit and obs.tick - c.unfit < 14400) then
    c.unfit = obs.tick
    wb.log("company: not for " .. w.name .. " yet: " .. why)
  end
  return false
end

-- One company at a time for a target: it is there again only after five or ten minutes, and each
-- kill is one group's. Five stood by Chok'sul's place on 25 Dec, 17:26; Suxtok's five, there from
-- 16:59, saw him fall to two that came later and went home with nothing. The caller says on a board
-- of its own that a company is out; a word a minute and a half old is of one that is gone.
local OUT_FRESH = 90
local function out_board(id) return "companyout" .. board_id(id) end
local function others_out(obs, id)
  if M.OPEN[id].dungeon then return false end                       -- each five has its own Deadmines
  for _, name in ipairs(wb.posters(out_board(id)) or {}) do
    local e = name ~= me() and wb.posted(out_board(id), name)
    if type(e) == "table" and type(e.time) == "number" and obs.time - e.time < OUT_FRESH and obs.time - e.time > -5 then return true end
  end
  return false
end

local function take_down(c)
  if type(c.posted) == "number" then c.posted = { [c.posted] = true } end      -- as an older policy kept it
  for id in pairs(type(c.posted) == "table" and wb.post and c.posted or {}) do wb.post(board(id), nil) end
  c.posted = nil
end

local function tell(co, name, word, more)
  if name ~= me() then wb.tell(name, "company " .. word .. " " .. co.id .. (more and " " .. more or "")) end
end
local function tell_all(co, word, more)
  for name in pairs(co.members) do tell(co, name, word, more) end
end

local function over(obs, why, won)
  local c = store()
  local co = c.co
  c.co, c.look_at = nil, obs.tick + LOOK
  if not co then return end
  if co.caller == me() and wb.post then wb.post(out_board(co.quest), nil) end
  if co.caller == me() and wb.post and M.OPEN[co.quest].march then wb.post(march_board(M.OPEN[co.quest]), nil) end
  -- Asked in vain, nobody has walked a step for it: free for the next call at once. (Three of the
  -- first five for the Deadmines, 25 Dec, would have rested half an hour for the fourth's "no".)
  if not won and why ~= "too few said yes" and why ~= "no answer" and why ~= "the caller knows of none" and not string.find(why, "called before ours", 1, true) then c.rest = obs.tick + (why == "too late" and REST_LATE or REST) end
  wb.log(string.format("company: over for quest %d after %.0f s, %s", co.quest, (obs.tick - co.at) / 4, why))
  if #(obs.party or {}) > 0 then wb.leave_party() end
end
-- The caller's end is everybody's.
local function off(obs, co, why, won)
  tell_all(co, "off", (won and "won " or "lost ") .. why)
  over(obs, why, won)
end

-- Enough to begin: three with a healer or a tank among them, else four; the quest's own number if that is more.
local function enough(co, count)
  local n, sound, has = 0, false, {}
  for _, m in pairs(co.members) do
    if count(m) then n = n + 1 has[m.role] = true if m.role ~= "other" then sound = true end end
  end
  if M.OPEN[co.quest].dungeon then return n == 5 and has.tank and has.healer and true or false, n end
  return n >= math.max(M.OPEN[co.quest].players, sound and 3 or 4), n
end

-- Who leads: a tank, else one not in cloth, the higher level first.
local function choose_lead(co, count)
  local best, score
  for name, m in pairs(co.members) do
    if count(m) then
      local s = (m.role == "tank" and 1000 or m.role == "healer" and -1000 or 0) + (CLOTH[m.class] and -200 or 0) + (m.level or 0)
      if not best or s > score or (s == score and name < best) then best, score = name, s end
    end
  end
  return best
end

-- Whom we have been out with, by the life's record (lineage.lua): its friends, who shared a group with
-- us most (a name and the minutes), and who stood by us at a first: a boss, a dungeon's end, a march.
local function companions()
  local life, out = include("lineage").record(), {}
  local rec = type(life) == "table" and type(life.record) == "table" and life.record or {}
  for name in pairs(type(rec.friends) == "table" and rec.friends or {}) do out[string.lower(tostring(name))] = true end
  for _, d in ipairs(type(rec.deeds) == "table" and rec.deeds or {}) do
    for _, name in ipairs(type(d.with) == "table" and d.with or {}) do out[string.lower(tostring(name))] = true end
  end
  return out
end

-- The order they are asked in, by the caller and by one the call is handed to: one who holds the
-- quest before a guest, of guests the younger where they are over the dungeon's age, then the one who was a guest least often, then an old companion (the
-- owner's team, 26 Dec), then the nearest.
local function in_order(list)
  local old = companions()
  for _, e in ipairs(list) do e.old = old[string.lower(e.name)] == true end
  table.sort(list, function(a, b) if a.quest ~= b.quest then return a.quest == true end if (a.elder or 0) ~= (b.elder or 0) then return (a.elder or 0) < (b.elder or 0) end if a.times ~= b.times then return a.times < b.times end if a.old ~= b.old then return a.old end if a.d ~= b.d then return a.d < b.d end return a.name < b.name end)
end

local function call(obs, c, id, list)
  local w = M.OPEN[id]
  if not w.dungeon then wb.post(out_board(id), { time = obs.time }) end
  if w.march then sign(obs, w, { time = obs.time, since = obs.time }) end
  take_down(c)
  if #(obs.party or {}) > 0 then wb.leave_party() end          -- a chance group: the company is its own
  local co = { id = me() .. obs.tick, quest = id, caller = me(), phase = "call", at = obs.tick, members = {}, deaths = 0, heard = obs.tick }
  co.members[me()] = { class = obs.class, level = obs.level, role = part(w, obs.class), yes = true, mends = mends(obs, w) }
  in_order(list)
  local healer = obs.class == 5
  for _, e in ipairs(list) do healer = healer or part(w, e.class) == "healer" end
  healer = healer or co.members[me()].mends
  local picked, far = {}, flat(obs, meet(w, obs))
  for _, want in ipairs({ "healer", healer and "tank" or "mender", healer and "any" or "tank", "any" }) do
    for _, e in ipairs(list) do
      if #picked < MOST - 1 and not e.taken and (want == "any" or want == "mender" and e.mends or part(w, e.class) == want) and
         not (w.dungeon and want == part(w, obs.class)) then                  -- (one of each will do there)
        e.taken = true
        picked[#picked + 1] = e
        far = math.max(far, e.d)
        if want ~= "any" then break end
      end
    end
  end
  co.till = obs.tick + (w.gather or far > FAR_OFF and LATE or SOON)
  c.co = co
  local names = {}
  for _, e in ipairs(picked) do
    co.members[e.name] = { class = e.class, level = e.level, role = part(w, e.class), mends = e.mends }
    names[#names + 1] = e.name
    tell(co, e.name, "call", string.format("%d %d", id, (co.till - obs.tick) / 4))
  end
  appoint(co, w)
  if w.dungeon then                                  -- all five or none: who else could be asked
    co.spare = {}
    for _, e in ipairs(list) do if not e.taken then co.spare[#co.spare + 1] = { name = e.name, class = e.class, level = e.level, d = e.d, mends = e.mends } end end
  end
  local with = 0
  for _, e in ipairs(picked) do if e.old then with = with + 1 end end
  -- How far they come is said, as an old companion may now come from farther than a stranger would.
  wb.log(string.format("company: calling %s for %s (quest %d), %d old companions, the farthest %.0f yd from the meeting", table.concat(names, ", "), w.name, id, with, far))
end

-- The board of a quest: ourselves on it, and the call when we have waited longest. True: called.
local function others(obs, id)
  local w, all = M.OPEN[id], {}
  local at, side = meet(w, obs), side_of(obs)
  for _, name in ipairs(at and wb.posters(board(id)) or {}) do
    local e = name ~= me() and wb.posted(board(id), name)
    if type(e) == "table" and type(e.time) == "number" and type(e.since) == "number" and type(e.x) == "number" and type(e.y) == "number" and
       type(e.level) == "number" and type(e.class) == "number" and e.side == side and e.map == at.map and
       obs.time - e.time < FRESH and obs.time - e.time > -5 and e.level >= w.low and (e.level <= w.high or e.holds == false and helps(w, e.class, e.level)) then
      local d = flat(e, at)
      if d <= (w.reach or REACH) then all[#all + 1] = { name = name, d = d, class = e.class, mends = w.mends and MENDERS[e.class] and e.mends == true or nil, level = e.level, guest = e.holds == false, quest = e.holds ~= false and e.unasked ~= true, elder = e.level > w.high and e.level or 0, times = (e.holds == false or e.unasked == true) and tonumber(e.times) or 0, since = e.since } end
    end
  end
  return all
end
local function read(obs, c, id)
  local w, side = M.OPEN[id], side_of(obs)
  c.since[id] = c.since[id] or obs.time
  local quest = held(obs, id)
  local ours = quest ~= nil and not elder(obs, w)
  wb.post(board(id), { map = obs.map, x = obs.x, y = obs.y, level = obs.level, class = obs.class, time = obs.time, since = c.since[id], side = side,
                       holds = ours, unasked = ours and quest.unasked or nil, times = tonumber(c.guested) or 0, mends = mends(obs, w) })
  c.posted = type(c.posted) == "table" and c.posted or {}
  c.posted[id] = true
  -- A guest never calls, and nobody waits for it to: it would take the place of one who holds the quest.
  -- (Nor does it read the board: hundreds may stand there.)
  if not ours then return false end
  local first, sound, has = true, role(obs.class) ~= "other", { [part(w, obs.class)] = true }
  if mends(obs, w) then has.healer = true end
  local all = others(obs, id)
  for _, e in ipairs(all) do
    has[part(w, e.class)] = true
    if e.mends then has.healer = true end
    if role(e.class) ~= "other" then sound = true end
    -- One with a quest there calls before one without, whoever waits longer.
    local mine = not quest.unasked
    if not e.guest and (e.quest and not mine or e.quest == mine and (e.since < c.since[id] or e.since == c.since[id] and e.name < me())) then first = false end
  end
  if w.dungeon and not (has.tank and has.healer) or others_out(obs, id) then return false end
  if first and #all + 1 >= math.max(w.players, sound and 3 or 4) then
    if w.land then                                   -- is the way in one for us? Asked before five set out
      local ok, why = rows.way(w, side, obs)
      if ok == nil then c.look_at = obs.tick + 4 return true end      -- not on to a lesser one meanwhile
      if not ok then
        wb.log("company: not for " .. w.name .. " at our level: " .. tostring(why))
        was_in(w.dungeon, obs.level)
        wb.post(board(id), nil)
        c.posted[id] = nil
        return false
      end
    end
    call(obs, c, id, all)
    return true
  end
  return false
end

-- A dungeon's caller who cannot come hands the call on: to one who is there already, else to the
-- first by name. Lixmir, who called the first five of the Horde for the Deadmines, found no way to the
-- inn, and that ended it for all five (26 Dec, 15:08). False: nobody to take it.
local function hand_on(obs, co, why)
  if not M.OPEN[co.quest].dungeon or co.phase ~= "meet" or co.caller ~= me() then return false end
  local heir, there
  for name, m in pairs(co.members) do
    if name ~= me() and m.yes and not m.out then
      local here = m.here == true
      if not heir or here and not there or here == there and name < heir then heir, there = name, here end
    end
  end
  if not heir then return false end
  local list = {}
  for name, m in pairs(co.members) do
    if name ~= me() then
      if m.yes and not m.out then list[#list + 1] = string.format("%s:%d:%d:%d", name, m.class, m.level, (m.here and 1 or 0) + (m.mends and 2 or 0))
      else tell(co, name, "off", "lost no answer") end
    end
  end
  table.sort(list)
  tell(co, heir, "take", string.format("%d %s", math.max(0, (co.till - obs.tick) / 4), table.concat(list, " ")))
  for name, m in pairs(co.members) do if name ~= me() and name ~= heir and m.yes and not m.out then tell(co, name, "under", heir) end end
  wb.log("company: " .. heir .. " has the call from here")
  over(obs, why)
  return true
end

-- "stay_out N" (M.input, below): for N minutes no board takes our name and no call is
-- answered. The end is a wall time — obs.time goes on over a restart, the tick begins
-- again (as closed_kept.lua keeps its times) — in memory and in the character's store,
-- so it outlives a reload and a restart. An older store has no stay_out: nothing is
-- filled in, and the character is not out.
local MOST_OUT = 7200                 -- seconds: the 120 minutes of M.input
local function staying_out(obs)
  if include("prize").busy() then return true end     -- a prize to make by a day: no dungeon before it is made
  local c = store()
  if c.out == nil and not c.out_read then
    c.out_read = true
    local k = rawget(wb, "kept") and wb.kept()
    if type(k) == "table" and type(k.stay_out) == "number" then c.out = k.stay_out end
    if c.out and type(obs.time) == "number" and obs.time < c.out and c.out - obs.time <= MOST_OUT then
      wb.log(string.format("company: out of companies, as before the restart, %g min more", (c.out - obs.time) / 60))
    end
  end
  -- (Two hours is the most the word gives: an end further off is from before the clock was set back, and is over.)
  if type(c.out) == "number" and type(obs.time) == "number" and obs.time < c.out and c.out - obs.time <= MOST_OUT then return c.out end
end

local WORDS = {}
function WORDS.call(obs, c, peer, id, quest, seconds)
  if staying_out(obs) then return end                -- out of companies: a call gets no word (stay_out, below)
  quest, seconds = tonumber(quest), tonumber(seconds)
  local function answer(word, more) wb.tell(peer, "company " .. word .. " " .. id .. " " .. more) end
  if not quest or not seconds or not M.OPEN[quest] then return answer("no", "unknown") end
  if not free(obs, quest, peer) then return answer("no", "busy") end
  take_down(c)
  if #(obs.party or {}) > 0 then wb.leave_party() end
  c.co = { id = id, quest = quest, caller = peer, phase = "meet", at = obs.tick, till = obs.tick + seconds * 4, members = {}, heard = obs.tick }
  wb.log(string.format("company: %s calls for %s (quest %d): going", peer, M.OPEN[quest].name, quest))
  answer("yes", string.format("%d %d", obs.class, obs.level))
end
-- To the caller.
function WORDS.yes(obs, c, peer, id, class, level)
  local co = mine()
  local m = co and co.id == id and co.caller == me() and co.members[peer]
  if not m or m.out then wb.tell(peer, "company off " .. id .. " lost it is over") return end
  m.yes, m.class, m.level = true, tonumber(class) or m.class, tonumber(level) or m.level
  if not m.mends then m.role = part(M.OPEN[co.quest], m.class) end       -- (else by appoint)
end
function WORDS.no(obs, c, peer, id) local co = mine() if co and co.id == id and co.caller == me() then co.members[peer] = nil end end
function WORDS.here(obs, c, peer, id) local co = mine() local m = co and co.id == id and co.members[peer] if m then m.here = true end end
function WORDS.have(obs, c, peer, id) local co = mine() local m = co and co.id == id and co.members[peer] if m then m.have = true end end
function WORDS.out(obs, c, peer, id, ...)
  local co = mine()
  if co and co.id == id and co.caller == me() and co.members[peer] and not co.members[peer].out then
    co.members[peer].out = true
    wb.log("company: without " .. peer .. ": " .. table.concat({ ... }, " "))
  end
end
-- From the caller.
local function from_caller(peer, id)
  local co = mine()
  if co and co.id == id and co.caller == peer and peer ~= me() then return co end
end
function WORDS.off(obs, c, peer, id, how, ...)
  if from_caller(peer, id) then over(obs, table.concat({ ... }, " "), how == "won") end
end
function WORDS.set(obs, c, peer, id, ...)
  local co = from_caller(peer, id)
  if not co then return end
  co.heard, co.members = obs.tick, {}
  for _, name in ipairs({ ... }) do co.members[name] = {} end
end
function WORDS.still(obs, c, peer, id, phase, lead)
  local co = from_caller(peer, id)
  if not co then return end
  co.heard, co.lead = obs.tick, lead ~= "-" and lead or nil
  if phase == "hunt" and co.phase ~= "hunt" then
    co.phase, co.till = "hunt", obs.tick + HUNT + SILENT
    wb.log("company: the hunt begins, " .. tostring(co.lead) .. " leads")
  end
end
-- The caller cannot come: the call is ours now, with those who said yes, and whoever stands on the board to fill it up.
function WORDS.take(obs, c, peer, id, seconds, ...)
  local co = from_caller(peer, id)
  seconds = tonumber(seconds)
  if not co or not seconds or co.phase ~= "meet" then return end
  local w = M.OPEN[co.quest]
  co.caller, co.heard, co.said, co.till, co.members = me(), obs.tick, nil, obs.tick + seconds * 4, {}
  for _, one in ipairs({ ... }) do
    local name, class, level, here = string.match(one, "^(%w+):(%d+):(%d+):(%d)$")
    if name then
      class, level = tonumber(class), tonumber(level)
      here = tonumber(here)                          -- 1: there already; 2 more: can heal (M.OPEN, mends)
      co.members[name] = { class = class, level = level, role = part(w, class), yes = true, here = here % 2 == 1 or nil, mends = here >= 2 or nil }
    end
  end
  co.members[me()] = { class = obs.class, level = obs.level, role = part(w, obs.class), yes = true, here = co.here and true or nil, mends = mends(obs, w) }
  co.spare = others(obs, co.quest)
  in_order(co.spare)
  wb.log(string.format("company: the call for %s is ours, from %s, %d others on the board", w.name, peer, #co.spare))
end
function WORDS.under(obs, c, peer, id, heir)
  local co = from_caller(peer, id)
  if not co or not heir then return end
  co.caller, co.heard = heir, obs.tick
  wb.log("company: " .. heir .. " calls in place of " .. peer)
end
-- All five are there: the run is the dungeon party's from here (dungeon/chance.lua).
local function begin(obs, co, names)
  local c, w = store(), M.OPEN[co.quest]
  c.co, c.look_at, c.began = nil, obs.tick + LOOK, obs.tick
  if #(obs.party or {}) > 0 then wb.leave_party() end
  if w.journey then
    local ok, why = include("abroad").begin(obs, w.dungeon, names)
    wb.log(string.format("company: %s, %s: %s", table.concat(names, ", "), w.name, ok and "we set out" or "not now, " .. tostring(why)))
    if not ok then c.rest = obs.tick + REST end
    return
  end
  local five = {}
  for _, n in ipairs(names) do five[n] = true end
  local ok, why = false, "another five is on its way"
  if not (w.march and before_us(obs, w, co, five)) then ok, why = include("dungeon/chance").begin(names, w.dungeon) end
  wb.log(string.format("company: %s for %s: %s", table.concat(names, ", "), w.name, ok and "the run begins" or "no run, " .. tostring(why)))
  local q = held(obs, co.quest)
  if ok and guest(w) and (elder(obs, w) or not q or q.unasked) then
    c.guested = (tonumber(c.guested) or 0) + 1
    wb.log(string.format("company: a guest for %s, with none of its quests: our run no. %d as one", w.name, c.guested))
  end
  if ok then c.run = { quest = co.quest, at = obs.time, free = obs.free_slots } else c.rest = obs.tick + REST end
  if not w.march then return end
  wb.post(march_board(w), ok and { time = obs.time } or nil)
  if ok then
    c.run.five = names
    wb.log(string.format("company: on the march, %d others at it now", (marching(obs, w, five))))
  end
end
function WORDS.begin(obs, c, peer, id, ...)
  local co = from_caller(peer, id)
  if co and M.OPEN[co.quest].dungeon then begin(obs, co, { ... }) end
end
-- From the lead.
function WORDS.hit(obs, c, peer, id, guid)
  local co = mine()
  if co and co.id == id and co.lead == peer then co.hit, co.hit_at = guid, obs.tick end
end

function M.heard(peer, text)
  if string.sub(text, 1, 8) ~= "company " then return false end
  local box = store().inbox
  if #box < 40 then box[#box + 1] = { peer = string.lower(peer), text = text } end
  return true
end
function M.invited(name)
  local co = mine()
  if not co and inside then return false end
  if not co then return nil end                      -- band.lua's to answer
  return string.lower(name) == co.caller
end

-- The owner's word "stay_out N" (horde.lua, alliance.lua, world/quester.lua): for N minutes
-- no board takes our name and no call is answered — a moment when none of the group is
-- inside a dungeon (the owner, 28 Dec, moving the fifties to another computer). `stay_out 0`
-- ends it. At most 120 minutes, whatever number comes; a word that is not a number gets a
-- plain answer in the log. The end is a wall time (obs.time goes on over a restart), in
-- memory and in the character's store: it outlives a reload and a restart.
function M.input(text, shown)
  local want = text:match("^stay_out%s*(%S*)$")
  if not want then return false end
  local minutes = tonumber(want)
  if not minutes then
    wb.log("stay_out: " .. (want == "" and "(nothing)" or ("\"" .. want .. "\"")) ..
           " is no number of minutes; the word is \"stay_out 45\", 0 to 120")
    return true
  end
  minutes = math.min(MOST_OUT / 60, math.max(0, minutes))
  local now = shown and tonumber(shown.time)
  if not now then
    wb.log("stay_out: no time to go by yet; say the word again in a tick")
    return true
  end
  local c = store()
  c.out_read, c.out = true, minutes > 0 and now + minutes * 60 or nil
  take_down(c)                                       -- what stands comes down at once
  if rawget(wb, "kept") and rawget(wb, "keep") then
    local k = wb.kept()
    k = type(k) == "table" and k or {}
    if k.stay_out ~= c.out then k.stay_out = c.out wb.keep(k) end   -- it replaces the whole table: read first, then written
  end
  wb.log(c.out and string.format("company: out of companies for %g min", minutes) or "company: out of companies no more")
  return true
end

local function in_party(obs, name)
  for _, m in ipairs(obs.party or {}) do if m.name and string.lower(m.name) == name then return m end end
end

-- A dungeon's five: in place of one who said no, did not answer or dropped out on the way, the
-- next of the kind that is wanting, while there is time to come. True while one is asked.
-- (Peltok, of the first five, 25 Dec, found no way after 22 s, and all five parted.)
local PACE, SPARE_TIME = 0.8, 480                         -- ticks for a yard in a line, bends in it; and some over
local function refill(obs, co, w)
  local n, has = 0, {}
  for name, m in pairs(co.members) do
    if m.out then co.members[name] = nil
    elseif not m.yes and obs.tick - (co.asked_at or co.at) >= ANSWERS then
      tell(co, name, "off", "lost no answer")
      co.members[name] = nil
    else
      if not m.yes then return true end
      n = n + 1
      if m.class == 5 then has.priest = true end
    end
  end
  appoint(co, w)
  for _, m in pairs(co.members) do has[m.role] = true end
  if type(co.spare) ~= "table" or n >= MOST then return false end
  -- A priest before one who heals for want of one, though such a one is among us.
  local wants = not has.tank and { "tank" } or not has.healer and { "healer", w.mends and "mender" } or w.mends and not has.priest and { "healer", "any" } or { "any" }
  for _, want in ipairs(wants) do
    for i, e in ipairs(co.spare) do
      if (want == "any" or want == "mender" and e.mends or part(w, e.class) == want) and (e.d or 0) * PACE + SPARE_TIME <= co.till - obs.tick then
        table.remove(co.spare, i)
        co.members[e.name], co.asked_at = { class = e.class, level = e.level, role = part(w, e.class), mends = e.mends }, obs.tick
        appoint(co, w)
        tell(co, e.name, "call", string.format("%d %d", co.quest, (co.till - obs.tick) / 4))
        wb.log("company: calling " .. e.name .. " in place of one who did not come")
        return true
      end
    end
  end
  return false
end

-- The caller's part, a tick: answers, invitations, the start, the lead, the end.
local function tend(obs, co)
  local w = M.OPEN[co.quest]
  local function going(m) return m.yes and not m.out end
  if w.dungeon and refill(obs, co, w) and co.phase == "call" then return end
  if co.phase == "call" then
    local waiting = false
    for _, m in pairs(co.members) do if not m.yes then waiting = true end end
    if waiting and obs.tick - (co.asked_at or co.at) < ANSWERS then return end
    for name, m in pairs(co.members) do if not m.yes then tell(co, name, "off", "lost no answer") co.members[name] = nil end end
    if not enough(co, going) then
      -- Asked in vain: nobody has walked a step for it, so the next look asks again.
      tell_all(co, "off", "lost too few said yes")
      wb.log("company: too few said yes")
      store().co, store().look_at = nil, obs.tick + LOOK
      wb.post(out_board(co.quest), nil)
      return
    end
    local names = {}
    for name in pairs(co.members) do names[#names + 1] = name end
    table.sort(names)
    co.phase = "meet"
    tell_all(co, "set", table.concat(names, " "))
    wb.log("company: " .. table.concat(names, ", ") .. string.format(" meet for %s, %.0f s", w.name, (co.till - obs.tick) / 4))
  end
  if obs.tick - (co.said or -99) >= 20 or obs.tick < (co.said or 0) then
    co.said = obs.tick
    tell_all(co, "still", co.phase .. " " .. (co.lead or "-"))
    if not w.dungeon then wb.post(out_board(co.quest), { time = obs.time }) end
    for name, m in pairs(co.members) do                     -- one invitation at a time
      if not w.dungeon and name ~= me() and going(m) and not in_party(obs, name) and (co.phase == "meet" or m.here) and
         (not m.asked or obs.tick - m.asked >= 80 or obs.tick < m.asked) and #(obs.party or {}) < 4 then
        m.asked = obs.tick
        wb.invite(name)
        break
      end
    end
  end
  if not enough(co, going) then
    -- (One asked in a dropped one's place has a few seconds to say yes.)
    local asked = false
    for _, m in pairs(co.members) do asked = asked or w.dungeon and not m.yes and not m.out end
    if asked then return end
    return off(obs, co, "too few left")
  end
  if co.phase == "meet" then
    local all = true
    for _, m in pairs(co.members) do if going(m) and not m.here then all = false end end
    local late = obs.tick >= co.till
    if not all and not late then return end
    local function here(m) return going(m) and m.here end
    local will, n = enough(co, here)
    if not will then return off(obs, co, string.format("%d came in time", n)) end
    for name, m in pairs(co.members) do if not here(m) then tell(co, name, "off", "lost too late") co.members[name] = nil end end
    if w.dungeon then                                      -- the tank first, then the healer (chance.begin)
      local names = {}
      for _, want in ipairs({ "tank", "healer", "any" }) do
        local list = {}
        for name, m in pairs(co.members) do if not m.named and (want == "any" or m.role == want) then list[#list + 1] = name end end
        table.sort(list)
        for i = 1, want == "any" and #list or 1 do names[#names + 1] = list[i] co.members[list[i]].named = true end
      end
      tell_all(co, "begin", table.concat(names, " "))
      return begin(obs, co, names)
    end
    co.phase, co.till, co.said, co.lead = "hunt", obs.tick + HUNT, nil, choose_lead(co, here)
    wb.log(string.format("company: %d set out for %s, %s leads", n, w.name, tostring(co.lead)))
    return
  end
  -- The hunt.
  local have, lack = 0, 0
  for name, m in pairs(co.members) do
    local p = name == me() and obs or in_party(obs, name)
    local dead = p and (p.dead or p.ghost) or false
    if dead and not m.dead then
      co.deaths = (co.deaths or 0) + 1
      wb.log("company: " .. name .. " fell")
    end
    m.dead = dead
    -- One taken away (a stone home, a flight from players) would have the lead wait for it to the end.
    local l = co.lead == me() and obs or co.lead and in_party(obs, co.lead)
    if name ~= me() and name ~= co.lead and not m.out and not dead then
      if p and p.x and l and l.x and flat(p, l) <= AWAY or not (l and l.x) then m.astray = nil
      elseif not m.astray or obs.tick < m.astray then m.astray = obs.tick
      elseif obs.tick - m.astray > ASTRAY then
        m.out = true
        tell(co, name, "off", "lost gone astray")
        wb.log("company: without " .. name .. ": three minutes away from the lead")
      end
    end
    if m.have then have = have + 1 elseif not dead and not m.out then lack = lack + 1 end
  end
  if have > 0 and not co.first then co.first = obs.tick end
  if have > 0 and lack == 0 then return off(obs, co, string.format("%s is dead, %d have it", w.name, have), true) end
  if co.first and obs.tick - co.first > 480 then return off(obs, co, string.format("%s is dead, %d have it, %d do not", w.name, have, lack), true) end
  if (co.deaths or 0) >= DEATHS then return off(obs, co, "two fell") end
  if obs.tick >= co.till then return off(obs, co, "the time is up") end
  local lead = co.members[co.lead]
  if not lead or lead.dead or lead.out then
    co.lead, co.said = choose_lead(co, function(m) return going(m) and not m.dead end), nil
    if not co.lead then return off(obs, co, "nobody to lead") end
    wb.log("company: " .. co.lead .. " leads now")
  end
end

-- Over a restart: memory is lost, the kept file is not. Goldan, at the meeting place with two more of
-- a Deadmines five, was logged out for half a minute (25 Dec, 17:48), knew of no company when it came
-- back and went off to hand in a quest. Kept by the clock, as ticks begin anew: who is in it, how far
-- it is, and the run a five has begun.
local FLAGS = { "yes", "here", "have", "out" }
local function mark_of(c)
  local co = type(c.co) == "table" and c.co.phase ~= "call" and type(c.co.members) == "table" and c.co or nil
  if not co and type(c.run) ~= "table" then return nil end
  if not co then return "run " .. tostring(c.run.at) .. " " .. tostring(c.run.across) .. " " .. tostring(c.run.ended ~= nil) end
  local l = {}
  for name, m in pairs(co.members) do
    local s = name .. ":" .. tostring(m.role)
    for _, f in ipairs(FLAGS) do s = s .. (m[f] and "1" or "0") end
    l[#l + 1] = s
  end
  table.sort(l)
  return table.concat({ tostring(co.id), tostring(co.caller), co.phase, tostring(co.lead), tostring(co.by), tostring(co.have), tostring(co.deaths), tostring(co.first), tostring(co.till), table.concat(l, " ") }, "|")
end
local function keep(obs, c)
  if not (wb.keep and wb.kept) then return end
  local mark = mark_of(c)
  if mark == c.kept_mark then return end
  c.kept_mark = mark
  local k = wb.kept() or {}
  k.company = nil
  if mark then
    local co = c.co
    local function clock(tick) return type(tick) == "number" and obs.time + (tick - obs.tick) / 4 or nil end
    k.company = { run = type(c.run) == "table" and { quest = c.run.quest, at = c.run.at, free = c.run.free, five = c.run.five, across = c.run.across, ended = c.run.ended } or nil }
    if type(co) == "table" then
      local all = {}
      for name, m in pairs(co.members) do
        all[name] = { class = m.class, level = m.level, role = m.role, mends = m.mends }
        for _, f in ipairs(FLAGS) do all[name][f] = m[f] and true or nil end
      end
      k.company.co = { id = co.id, quest = co.quest, caller = co.caller, phase = co.phase, lead = co.lead, by = co.by, have = co.have, deaths = co.deaths,
                       at = clock(co.at), till = clock(co.till), first = clock(co.first), members = all, spare = co.spare }
    end
  end
  wb.keep(k)
end
-- Once in a memory, at the first look. True while it waits for our quest log, which comes a moment after us.
local function recall(obs, c)
  if c.recalled then return false end
  local k = wb.keep and wb.kept and wb.kept()
  local any = type(k) == "table" and k.company ~= nil
  k = any and type(k.company) == "table" and k.company or {}
  local s, now = k.co, obs.time
  local good = not c.co and type(s) == "table" and M.OPEN[s.quest] and type(s.id) == "string" and type(s.caller) == "string" and type(s.members) == "table" and
               (s.phase == "meet" or s.phase == "hunt") and type(s.at) == "number" and type(s.till) == "number" and s.at <= now + 5 and now < s.till + SILENT / 4
  if good and #(obs.quests or {}) == 0 then
    c.asleep = c.asleep or obs.tick
    if obs.tick >= c.asleep and obs.tick - c.asleep < 80 then return true end
  end
  c.recalled, c.asleep = true, nil
  c.kept_mark = any and "of before" or nil                 -- what is there is written over, or taken out
  if type(k.run) == "table" and type(k.run.at) == "number" and not c.run then c.run = { quest = k.run.quest, at = math.min(k.run.at, now or k.run.at), free = tonumber(k.run.free),
    five = type(k.run.five) == "table" and k.run.five or nil, across = k.run.across == true or nil, ended = type(k.run.ended) == "table" and k.run.ended or nil } end
  if not good then return false end
  local function tick(at) return type(at) == "number" and obs.tick + math.floor((at - now) * 4 + 0.5) or nil end
  local co = { id = s.id, quest = s.quest, caller = s.caller, phase = s.phase, lead = s.lead, have = s.have, deaths = tonumber(s.deaths) or 0,
               at = tick(s.at), till = tick(s.till), first = tick(s.first), heard = obs.tick, members = {}, spare = type(s.spare) == "table" and s.spare or nil }
  if s.by ~= nil then co.by = s.by end
  for name, m in pairs(s.members) do if type(name) == "string" and type(m) == "table" then co.members[name] = m end end
  c.co = co
  wb.log(string.format("company: back in the company of %s for %s after a restart", co.caller, M.OPEN[co.quest].name))
  if co.caller ~= me() then tell(co, co.caller, "back") end
  return false
end
-- To the caller, from one who was away: is there still a company, and are we of it?
function WORDS.back(obs, c, peer, id)
  local co = mine()
  local m = co and co.id == id and co.caller == me() and co.members[peer]
  if not co or co.id ~= id then wb.tell(peer, "company off " .. id .. " lost the caller knows of none")
  elseif not m or m.out then wb.tell(peer, "company off " .. id .. " lost it went on without us") end
end

-- In a dungeon with no run on: it is over, or given up too far from the door.
-- Nothing here knows that map. The server puts one without a group outside after
-- a minute, so: out of any group, into none, and we wait for that; what strikes
-- us is fought. The first five to end so were in new groups three seconds on
-- (band.lua), the minute was called off, and four of them hunted elites alone
-- in there (25 Dec, 22:00:24). Not put out in a minute and a half: the hearthstone.
local maps
local function stranded(obs)
  if not maps then
    maps = {}
    local all = include("dungeon/instances").instances or {}
    for _, w in pairs(M.OPEN) do if w.dungeon and not w.journey and all[w.dungeon] then maps[all[w.dungeon].map] = w.name end end
  end
  local name = maps[obs.map]
  if not name or obs.dead or obs.ghost then inside = nil return false end
  if not inside or obs.tick < inside then
    inside = obs.tick
    wb.log("company: still in " .. name .. " and no run on: out of the group, to be put outside")
  end
  if #(obs.party or {}) > 0 and (obs.tick - inside) % 8 == 0 then wb.leave_party() end
  if obs.in_combat then return false end
  local since = obs.tick - inside
  if since >= 360 and (since - 360) % 120 == 0 and include("travel").home(obs, "not put out of " .. name) then return true end
  if obs.moving then wb.stop() end
  return true
end

-- In a run (the policy calls this each tick of one): the march's sign, and that we have been over the sea.
function M.sign(obs)
  local c = store()
  local w = type(c.run) == "table" and M.OPEN[c.run.quest]
  if not w or not w.march or not wb.post or type(obs.time) ~= "number" then return end
  sign(obs, w)
  if not c.run.across and obs.map == w.at.map then c.run.across = true keep(obs, c) end
end

-- A march is over. Out there no town takes us in: what is off is put on again (a five given up while
-- it walked undressed: enemy_ground.lua keeps the pieces on file), then home by the stone, tried until
-- we are there; while it cools the tick is life's. At home the march goes into the record, won or lost.
-- True while it has the tick.
local HOME = 500                                       -- yards: travel.home's, within which the stone would bring us nowhere
local function homeward(obs, c, w)
  local run, chance = c.run, include("dungeon/chance")
  if chance.on() then return true end                  -- not over: the tick is the party's
  if not run.ended then
    local last = chance.last() or {}
    run.ended = { why = tostring(last.why or "no word of it"), won = last.done == true, bosses = last.bosses or 0 }
    wb.log(string.format("company: %s is over after %.0f min: %s, %d bosses down", w.name, (obs.time - (tonumber(run.at) or obs.time)) / 60, run.ended.why, run.ended.bosses))
    if wb.keep and wb.kept then
      local k = wb.kept() or {}
      if type(k.enemy_ground) == "table" then memory.enemy_ground = k.enemy_ground end
      k.crossing = nil                                 -- of a run that is no more: the next would take it up
      wb.keep(k)
    end
    keep(obs, c)
  end
  sign(obs, w)
  local ground = include("dungeon/enemy_ground")
  if ground.on() then
    ground.stop("the march is over")
    if ground.step(obs) then return true end
    if ground.on() then return false end
  end
  local map, x, y
  if wb.home then map, x, y = wb.home() end
  if obs.map ~= w.meet.map and not (map == obs.map and x and flat({ x = x, y = y }, obs) < HOME) then
    local travel = include("travel")
    -- Enough of it: up at the spirit healer (life.recover), by Sentinel Hill, and home from there, not by
    -- the body among those who killed us. (Husdan's five fell to the same players at the mine three
    -- times, 26 Dec, 09:38 to 10:02.)
    if obs.dead or obs.ghost then
      if type(memory.life) == "table" then memory.life.crowded = true end
      return false
    end
    if obs.in_combat then return false end
    if travel.homing(obs) then return true end
    -- In the dungeon itself: put out first (stranded).
    if obs.map ~= w.at.map or obs.tick % 4 ~= 0 then return false end
    return travel.home(obs, "home from " .. w.name) and true or false
  end
  if run.across then
    local with = {}
    for _, n in ipairs(run.five or {}) do if n ~= me() then with[#with + 1] = (string.gsub(n, "^%l", string.upper)) end end
    include("lineage").deed("march", w.name, { won = run.ended.won, bosses = run.ended.bosses, level = obs.level, with = with })
  end
  wb.log(string.format("company: home from %s, %s, after %.0f min", w.name, run.ended.won and "won" or "lost", (obs.time - (tonumber(run.at) or obs.time)) / 60))
  wb.post(march_board(w), run.ended.won and { back = true } or nil)
  c.run, c.rest, c.signed = nil, obs.tick + REST, nil
  return false
end

local loaded = false
local look, pass_time, get_up
function M.look(obs)
  if not (wb.post and wb.posters and wb.posted and wb.tell) or type(obs.time) ~= "number" then return end
  if recall(obs, store()) then return end
  if type(store().shop) == "table" and (obs.dead or obs.ghost) then store().shop.died = true end
  -- Waiting for the others is not standing about with nowhere to go (life.lua: ten minutes of that and it
  -- takes the hearthstone). Deldan and Melbel, tank and healer, had waited a quarter of an hour at the inn
  -- and were gone the moment their run began (25 Dec, 18:36:50).
  if mine() and type(memory.life) == "table" then memory.life.stay = nil end
  local back = type(store().run) == "table" and M.OPEN[store().run.quest]
  if back and back.march and homeward(obs, store(), back) then return true end
  look(obs)
  keep(obs, store())
  local c, co = store(), mine()
  if c.fishing and not (co and co.phase == "meet") then c.fishing = nil include("fishing").stop(obs) end
  get_up(obs, c, co)
  if c.began == obs.tick then return true end
  -- With the line out nothing else has the tick: a buff would take it in again.
  if c.fishing and include("fishing").busy(obs) and pass_time(obs, co) then return true end
  return stranded(obs)
end
-- Fewer places free than when the run began (or that not known).
local function fuller(obs, run) return (obs.free_slots or 0) < (tonumber(run.free) or math.huge) end
-- Our inn lies nearer to where the five met than we stand.
local function nearer_home(obs, w)
  local at, map, x, y = meet(w, obs)
  if wb.home then map, x, y = wb.home() end
  return at ~= nil and map == at.map and map == obs.map and x ~= nil and flat({ x = x, y = y }, at) < flat(obs, at)
end

-- The boards in the order we read them: the dungeon of the highest levels first, as one five is all
-- we can join, and what lies there is the better for us. Before all of them those we hold a quest for.
local turn
local function in_turn(obs)
  if turn then
    local first, rest = {}, {}
    for _, id in ipairs(turn) do
      local q = held(obs, id)
      local to = q and not q.unasked and first or rest
      to[#to + 1] = id
    end
    for _, id in ipairs(rest) do first[#first + 1] = id end
    return first
  end
  turn = {}
  for id in pairs(M.OPEN) do turn[#turn + 1] = id end
  table.sort(turn, function(a, b) local v, w = M.OPEN[a], M.OPEN[b] if v.low ~= w.low then return v.low > w.low end return a < b end)
  return in_turn(obs)
end

function look(obs)
  if not (wb.post and wb.posters and wb.posted and wb.tell) or type(obs.time) ~= "number" then return end
  local c = store()
  if not loaded then                                 -- at a load: no post of ours stands, and we do not all read at once
    loaded = true
    for id, w in pairs(M.OPEN) do if held(obs, id) or guest(w) then wb.post(board(id), nil) end end
    -- The board is empty after a restart: one who has won a march says again that it can be done.
    if not staying_out(obs) then                     -- out of companies: no board takes our name, this one included
      local life = M.marches and include("lineage").record()
      for _, d in ipairs(type(life) == "table" and type(life.record) == "table" and type(life.record.deeds) == "table" and life.record.deeds or {}) do
        for _, w in pairs(M.OPEN) do if w.march and d.kind == "march" and d.what == w.name and d.won then wb.post(march_board(w), { back = true }) end end
      end
    end
    local sum = 0
    for i = 1, #me() do sum = (sum * 31 + string.byte(me(), i)) % LOOK end
    c.posted, c.look_at = nil, obs.tick + sum
  end
  local box = c.inbox
  c.inbox = {}
  for _, l in ipairs(box) do
    local words = {}
    for v in string.gmatch(l.text, "%S+") do words[#words + 1] = v end
    local said = WORDS[words[2]]
    if said and words[3] then said(obs, c, l.peer, unpack(words, 3)) end
  end
  if c.began == obs.tick then return end             -- the dungeon party's from the next tick
  local co = mine()
  if co then
    c.home = nil
    local quest = held(obs, co.quest)
    -- (Not for a dungeon: one of its quests done is not the run done.)
    if quest and quest.complete and not co.have and not M.OPEN[co.quest].dungeon then
      co.have = true
      if co.members[me()] then co.members[me()].have = true end
      tell(co, co.caller, "have")
    elseif not quest and not co.have and not guest(M.OPEN[co.quest]) then                     -- not in our log any more
      if co.caller == me() then return off(obs, co, "the quest is gone") end
      tell(co, co.caller, "out", "no such quest")
      return over(obs, "the quest is gone")
    end
    -- What takes us away from here is said, so that nobody waits for us.
    local life = memory.life or {}
    local away = life.leave and "leaving this ground" or life.ride and "bound for a ride" or life.leaving and "taking the hearthstone" or nil
    if away and not co.have then
      if co.caller == me() then
        if hand_on(obs, co, away) then return end
        return off(obs, co, "the caller is " .. away)
      end
      tell(co, co.caller, "out", away)
      return over(obs, away)
    end
    if co.caller == me() and M.OPEN[co.quest].march then
      local w = M.OPEN[co.quest]
      local first = obs.tick % 20 == 0 and co.phase == "meet" and before_us(obs, w, co, co.members)
      if first then return off(obs, co, "the five of " .. first .. " was called before ours") end
      sign(obs, w)
    end
    if co.caller == me() then return tend(obs, co) end
    -- A minute without a word: it is asked. One that was restarted and forgot us says so, and we are
    -- free at once (Hulsyn's five, 25 Dec, 18:04: four would have stood fifteen minutes at the inn).
    if obs.tick - co.heard > 240 and (not co.asked_caller or obs.tick - co.asked_caller >= 240 or obs.tick < co.asked_caller) then
      co.asked_caller = obs.tick
      tell(co, co.caller, "back")
    end
    if obs.tick - co.heard > (M.OPEN[co.quest].silent or SILENT) or obs.tick < co.heard or obs.tick > co.till + SILENT then return over(obs, "nothing from " .. co.caller) end
    return
  end
  if type(c.run) == "table" and not (M.OPEN[c.run.quest] and M.OPEN[c.run.quest].march) then      -- back from a dungeon: how it went
    local w, last = M.OPEN[c.run.quest], include("dungeon/chance").last()
    if w then
      wb.log(string.format("company: back from %s after %.0f min: %s, %d bosses down; %d free places, %s before", w.name, (obs.time - (tonumber(c.run.at) or obs.time)) / 60,
                           last and tostring(last.why) or "no word of it", last and last.bosses or 0, obs.free_slots or 0, tostring(c.run.free or "?")))
    end
    if w and w.dungeon then include("abroad").back(w.dungeon, last) end
    if w and w.unasked and last then was_in(w.dungeon, last.inside or obs.level) end
    if w and w.dungeon and fuller(obs, c.run) and nearer_home(obs, w) then c.home = w.name end
    c.run, c.rest = nil, obs.tick + REST
  end
  if type(c.look_at) == "number" and obs.tick < c.look_at and obs.tick >= c.look_at - LOOK then return end
  if obs.in_combat then return end                   -- looked at after the fight; our post, if any, stands
  c.look_at = obs.tick + LOOK
  -- On every board one is free for; off those it no longer is.
  if type(c.posted) == "number" then c.posted = { [c.posted] = true } end
  local out = staying_out(obs)
  for _, id in ipairs(in_turn(obs)) do
    local w = M.OPEN[id]
    if not held(obs, id) and not guest(w) then c.since[id] = nil end
    if out then
      if type(c.posted) == "table" and c.posted[id] then   -- out: what stands comes down, and nothing new goes up
        wb.post(board(id), nil)
        c.posted[id] = nil
      end
    elseif free(obs, id) then
      if read(obs, c, id) then return end
    elseif type(c.posted) == "table" and c.posted[id] then
      wb.post(board(id), nil)
      c.posted[id] = nil
    end
  end
end

-- ---------------------------------------------------------------- the hunt

local function strikable(u)
  local f = u.unit_flags or 0
  return not u.dead and not u.is_player and u.hostile and math.floor(f / 2) % 2 == 0 and math.floor(f / 256) % 2 == 0 and math.floor(f / 33554432) % 2 == 0
end
local function ours(obs)
  local set = { [obs.guid or ""] = true }
  for _, m in ipairs(obs.party or {}) do if m.guid then set[m.guid] = true end end
  return set
end
local function rested(u)
  return (u.health or 0) >= 0.75 * math.max(u.max_health or 1, 1) and
         (u.power_type ~= 0 or (u.max_power or 0) <= 0 or (u.power or 0) >= 0.5 * u.max_power)
end
-- All who live, near and rested.
local function ready(obs)
  if not rested(obs) then return false end
  for _, m in ipairs(obs.party or {}) do
    if m.online and not m.dead and (not m.in_view or (m.distance or 999) > TOGETHER or not rested(m)) then return false end
  end
  return true
end
-- Whom the lead has fought: what is on us already, the weakest first and the
-- target last; else, all being ready, the common one that stands most alone;
-- the target itself when nothing stands within 20 yd of it.
local function pick(obs, co)
  local w, set = M.OPEN[co.quest], ours(obs)
  local best, least
  for _, u in ipairs(obs.units or {}) do
    if strikable(u) and (u.distance or 99) < 45 and u.target and set[u.target] then
      local s = u.health + (u.entry == w.target and 1e6 or 0) - (u.guid == co.hit and u.entry ~= w.target and 60 or 0)
      if not best or s < least then best, least = u, s end
    end
  end
  if best then return best end
  if not ready(obs) then return nil end
  for _, u in ipairs(obs.units or {}) do
    if strikable(u) and (u.distance or 99) < 30 and math.abs((u.z or obs.z) - obs.z) < 12 then
      local by = 0
      for _, v in ipairs(obs.units) do
        if v ~= u and strikable(v) and v.x and u.x and flat(u, v) < 20 then by = by + 1 end
      end
      if u.entry ~= w.target or by == 0 then
        local s = u.distance + by * 15 - (u.guid == co.hit and 20 or 0)
        if not best or s < least then best, least = u, s end
      end
    end
  end
  return best
end

function M.fight(obs, engage)
  local co = mine()
  if not co or co.phase ~= "hunt" or obs.dead or obs.ghost then return false end
  local set = ours(obs)
  local foe = include("struck").pick(obs, function(u) return u.level <= obs.level + 5 end)      -- an enemy player who has struck one of us
  if foe then return engage(obs, foe) and true or false end
  if co.lead == me() then
    local u = pick(obs, co)
    if not u then co.hit = nil return false end
    if co.hit ~= u.guid or not co.hit_said or obs.tick - co.hit_said >= 12 or obs.tick < co.hit_said then
      co.hit, co.hit_said = u.guid, obs.tick
      tell_all(co, "hit", u.guid)
    end
    return engage(obs, u) and true or false
  end
  if not co.hit or not co.hit_at or obs.tick - co.hit_at > 40 or obs.tick < co.hit_at then return false end
  for _, u in ipairs(obs.units or {}) do
    -- Not before the lead has it: the first blow is the lead's.
    if u.guid == co.hit and not u.dead and (u.distance or 99) < 60 and ((u.target and set[u.target]) or u.health < u.max_health) then
      return engage(obs, u) and true or false
    end
  end
  return false
end

local function stand(obs) if obs.moving then wb.stop() end return true end

-- The wait at a pier is passed with fishing (fishing.lua): of 529 waits at the meeting places half
-- were over 158 s, 64 over ten minutes (newcomers' logs, 26 Dec). So far only the caller, one of
-- each five, to see how it goes. The lesson and the pole first, on the way there, but only while
-- another is still on the way too: nobody waits for it.
local function fetch_pole(obs, co)
  local w, c = M.OPEN[co.quest], store()
  if not w.fish or co.caller ~= me() or co.here then return false end
  local fishing, others = include("fishing"), false
  for name, m in pairs(co.members) do if name ~= me() and m.yes and not m.out and not m.here then others = true end end
  if others and fishing.lesson(obs, { near = w.fish, keep = include("errands").drink_floor }) then c.fishing = true return true end
  if c.fishing then c.fishing = nil fishing.stop(obs) end
  return false
end
-- One walks up to HERE - 5 yd of the meeting place, so a line 5 yd from there is still at it.
function pass_time(obs, co)
  local w = M.OPEN[co.quest]
  if not w.fish or co.caller ~= me() or not co.here then return false end
  local fishing = include("fishing")
  local o = { near = 5, left = (co.till - obs.tick) / 4, keep = include("errands").drink_floor }
  if not fishing.may(obs, o) or not fishing.hobby(obs, o) then return false end
  store().fishing = true
  return true
end

-- At a meeting place by an inn (Orgrimmar, the Undercity) the wait is passed in it: a drink, a chair, the fire (tavern.lua).
-- On 31 Dec, 08:00 to 10:07, the fives' waits there came to some 16 hours, all on the innkeeper's own point. Nothing further
-- than HERE from where we meet (less the reach of a circle's place), so nobody is ever "not there" for having sat down.
local INNKEEPER = 0x10000
local function sit_down(obs, at)
  local c = store()
  if obs.in_combat or not (wb.services and wb.objects) then return false end
  local keeper = c.inn_near
  if type(keeper) ~= "table" or keeper.x ~= at.x or keeper.y ~= at.y then
    local n = (wb.services(INNKEEPER, 0, 1) or {})[1]
    keeper = { x = at.x, y = at.y, yes = n ~= nil and flat(n, at) <= HERE - 5 }
    c.inn_near = keeper
  end
  if not keeper.yes then return false end
  c.at_table = true
  return include("world/tavern").step(obs, { x = at.x, y = at.y, z = at.z, within = HERE - 5 }, include("errands").repair_estimate(obs))
end
-- Up again when they set out, or it came to nothing. For a fight only for the moment.
function get_up(obs, c, co)
  if not c.at_table then return end
  local tavern = include("world/tavern")
  if co and co.phase == "meet" and co.here and not obs.dead and not obs.ghost then
    if obs.in_combat then tavern.pause(obs) end
    return
  end
  c.at_table = nil
  tavern.leave(obs)
end

-- At the meeting place for a dungeon: what sells is sold before we say we are
-- here. With no place free the party opens no body, and the quest's item stays
-- in it: all five of Pildan's had full bags at the end, two of them no item;
-- the traders had stood 45 yd from where they met (25 Dec, 22:39). Two minutes
-- at most; once a company. True while at it.
-- Before a march a place for each piece we wear that can wear out: they all come off on the way
-- (dungeon/enemy_ground.lua), and what finds no place loses a tenth a death. (Peshil, 26 Dec: 7
-- places for 9 pieces; axe and shield stayed on for four deaths, with 40 Small Furry Paws in the bags.)
local ROOM, SELLING, SELLER = 16, 480, 150
local function to_take_off(obs)
  local n = 0
  for _, i in ipairs(wb.items and wb.items() or obs.items or {}) do if i.worn and (i.max_durability or 0) > 0 then n = n + 1 end end
  return n
end
local function sold_off(obs, co)
  if co.sold == true then return false end
  local s = type(co.sold) == "table" and co.sold or nil
  local gear = M.OPEN[co.quest].march and to_take_off(obs) or nil
  if not s or type(s.at) ~= "number" or obs.tick < s.at then
    if (obs.free_slots or 0) >= ROOM then co.sold = true return false end
    s = { at = obs.tick, busy = obs.tick, free = obs.free_slots or 0 }
    co.sold = s
  end
  if obs.tick - s.at < SELLING then
    if include("errands").sell(obs, include("quest").keep(obs), SELLER, gear) then s.busy = obs.tick return true end
    if obs.tick - s.busy < 8 then return true end                  -- the errands look every fourth tick
  end
  co.sold = true
  wb.log(string.format("company: room for the dungeon: %d free places, were %d%s", obs.free_slots or 0, s.free, gear and string.format(", %d pieces to take off on the way", gear) or ""))
  return false
end

-- On the way in and while the others come: a quest of this dungeon that is on offer in our sight is
-- taken before we go in. Warden Thelwater gives 387 at 41 yd from where they meet for the Stockade;
-- four of the first ten took it after their run, and need a second one for it (26 Dec, 19:31). Which
-- giver has what is the game's data; how far to try and when to leave it is quest.lua's.
local function last_quests(obs, co)
  if obs.in_combat or not wb.quests_of then return false end
  local w, q = M.OPEN[co.quest], type(memory.quest) == "table" and memory.quest or {}
  for _, unit in ipairs(obs.units or {}) do
    local skip = type(q.skip) == "table" and q.skip[unit.guid]
    if unit.quest == "offer" and not unit.hostile and not (skip and obs.tick < skip) then
      for _, row in ipairs(wb.quests_of(unit.entry) or {}) do
        local held = false
        for _, have in ipairs(obs.quests or {}) do held = held or have.id == row.quest end
        if not row.ender and not held and (row.quest == co.quest or w.also and w.also[row.quest]) then
          if not include("quest").talk_to(obs, unit) then break end
          if co.giver ~= unit.guid then
            co.giver = unit.guid
            wb.log(string.format("company: %s has quest %d for %s: taken before we go in", unit.name or "a giver", row.quest, w.name))
          end
          return true
        end
      end
    end
  end
  return false
end

-- Out of a dungeon with full bags, by the hearthstone to the inn where the five met: its
-- traders are there. (26 Dec: of the 50 of the first ten Caverns fives 48 came out with 0 to
-- 2 places free, and 36 of 41 had sold nothing five minutes later; every trader was
-- "1,400 yards on foot".) Once a run, tried until the stone is in use, cooling or lost.
local function to_sell_home(obs)
  local c = store()
  if not c.home then return false end
  local travel = include("travel")
  if c.home == true then                              -- in use: hold still
    if travel.homing(obs) then return true end
    c.home = nil
    return false
  end
  if obs.dead or obs.ghost or obs.in_combat then return false end
  if travel.home(obs, "back from " .. c.home .. " with " .. (obs.free_slots or 0) .. " places free") then
    c.home = true                                    -- (from a mount: travel.homing sees to it)
    return true
  end
  c.home = nil
  return false
end

-- A tank without a shield, on its way to buy one (unfit). True while at it. Died on the way,
-- no way there, or not to be had: that trader is off for this level.
local function shopping(obs, walk)
  local c = store()
  local s = c.shop
  if type(s) ~= "table" then return false end
  local function ends(why)
    c.shop, c.look_at = nil, nil
    if why then
      if type(c.shieldless) ~= "table" then c.shieldless = {} end
      c.shieldless[s.entry] = obs.level
      wb.log("company: no shield from there: " .. why)
    end
    return false
  end
  if s.map ~= obs.map then return ends() end
  if s.died then return ends("we died on the way") end
  if obs.dead or obs.ghost or obs.in_combat then return false end
  for _, a in ipairs(obs.auras or {}) do if a.spell == 15007 then return false end end       -- Resurrection Sickness
  for _, item in ipairs(wb.items and wb.items() or obs.items or {}) do
    if item.inventory_type == 14 then
      c.shield = item.entry
      wb.log("company: we have a shield")
      return ends()
    end
  end
  local unit
  for _, u in ipairs(obs.units or {}) do if u.entry == s.entry and not u.dead then unit = u break end end
  if not unit or unit.distance > 4.5 then
    local how = walk(obs, unit or s, unit and 4 or 6)
    if how == "stuck" then return ends("no way there") end
    if how == "there" and not unit then return ends("nobody there") end
    if how == "there" then wb.approach(unit.guid, 3) end
    return true
  end
  if obs.moving then wb.stop() return true end
  if s.bought then                                   -- ten seconds for the bags to show it, as trades.lua waits
    if obs.tick - s.bought > 40 or obs.tick < s.bought then return ends("it did not come") end
    return true
  end
  if (obs.free_slots or 0) < 1 then
    -- The errands look every fourth tick: a no before that is none (16 of 74 went away with full
    -- bags the moment they stood there, 26 Dec, 07:01 to 07:55).
    if include("errands").sell(obs, include("quest").keep(obs), 20) then s.selling = obs.tick return true end
    s.selling = s.selling or obs.tick
    if obs.tick - s.selling < 8 and obs.tick >= s.selling then return true end
    return ends("no room for it")
  end
  local list = wb.vendor_items()
  if not list or list.npc ~= unit.guid then
    -- Asked again after a quarter minute, three times, as trades.lua asks.
    if not s.asked or obs.tick - s.asked > 60 or obs.tick < s.asked then
      s.asked, s.asks = obs.tick, (s.asks or 0) + 1
      if s.asks > 3 then return ends("the trader shows no wares") end
      wb.vendor(unit.guid)
    end
    return true
  end
  for _, item in ipairs(list.items) do
    if item.entry == s.item and (item.price or 0) <= obs.money then
      wb.log(string.format("company: buying a shield for %d", item.price or 0))
      s.bought = obs.tick
      wb.buy(s.item, 1)
      return true
    end
  end
  return ends("not sold, or too dear")
end

function M.go(obs, walk)
  local co = mine()
  if not co then return to_sell_home(obs) or shopping(obs, walk) end
  if obs.dead or obs.ghost or co.phase == "call" then return false end
  local w = M.OPEN[co.quest]
  local at = meet(w, obs)
  local function to(place, within)
    local how = walk(obs, place, within)
    if how == "stuck" then
      -- (Not while a way is planned or bent round something: that is no "stuck".) A way travel.lua
      -- refused for its ground stays refused for ten minutes: nothing to wait for. Else sixty ticks,
      -- a number nobody measured: how long one was without a way that came back is logged, to judge it by.
      co.stuck = (co.stuck or 0) + 1
      local hot = type(memory.travel) == "table" and memory.travel.too_hot
      hot = type(hot) == "table" and hot.map == obs.map and type(hot.x) == "number" and type(hot.y) == "number" and flat(hot, place) < 40
            and type(hot.at) == "number" and obs.tick >= hot.at and obs.tick - hot.at < 2400   -- as long as travel.lua holds to it; the record itself stays longer
      if hot or co.stuck >= 60 then
        if co.caller == me() then if not hand_on(obs, co, "no way for me") then off(obs, co, "no way for me") end
        else tell(co, co.caller, "out", "no way") over(obs, "no way there") end
        return false
      end
    elseif how == "going" then
      if (co.stuck or 0) > 4 then wb.log(string.format("company: a way again after %.0f s without", co.stuck / 4)) end
      co.stuck = 0
    end
    return true
  end
  if co.phase == "meet" then
    if fetch_pole(obs, co) then return true end
    if w.dungeon and (type(co.sold) == "table" or flat(obs, at) <= HERE) and sold_off(obs, co) then return true end
    if w.dungeon and last_quests(obs, co) then
      if store().at_table then include("world/tavern").pause(obs) end
      return true
    end
    if flat(obs, at) > HERE then
      if w.via and co.by == nil then                   -- the way there refused: by the place between
        local how = walk(obs, at, HERE - 5)
        if how ~= "stuck" then co.stuck = 0 return true end
        co.stuck = (co.stuck or 0) + 1
        if co.stuck < 12 then return true end
        co.by, co.stuck = true, 0
        wb.log("company: no straight way there: by " .. string.format("%.0f %.0f", w.via.x, w.via.y))
      end
      if co.by and flat(obs, w.via) > 40 then return to(w.via, 30) end
      if co.by then                                      -- there: the rest is another way than the one refused
        co.by = false
        include("travel").afresh()
      end
      return to(at, HERE - 5)
    end
    if not co.here or obs.tick - co.here >= 40 or obs.tick < co.here then
      if not co.here then wb.log("company: at the meeting place") end
      co.here = obs.tick
      if co.members[me()] then co.members[me()].here = true end
      tell(co, co.caller, "here")
    end
    if pass_time(obs, co) then return true end
    if sit_down(obs, at) then return true end
    if store().at_table then return true end           -- between two places: hangout.lua's own last step is not stopped
    return stand(obs)
  end
  if co.lead == me() then
    if not ready(obs) then return stand(obs) end
    if flat(obs, w.at) > 8 then return to(w.at, 5) end
    if not co.there then co.there = true wb.log("company: at " .. w.name .. "'s place") end
    return stand(obs)
  end
  local lead = co.lead and in_party(obs, co.lead)
  if not lead or not lead.x then return stand(obs) end         -- the caller sees to a lead who is gone
  if (lead.distance or 0) > WITH then return to({ map = obs.map, x = lead.x, y = lead.y, z = lead.z or obs.z }, WITH - 4) end
  return stand(obs)
end

return M
