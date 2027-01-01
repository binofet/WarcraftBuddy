-- Made by dev/tools/gen_callers.py from our own recordings and our leaders'
-- logs: who was seen to run off at low health ("ran off": finished first once
-- low), who was seen to call others with a spell ("summoned": killed first,
-- never put to sleep, gone to when it stays back) and who has them come into
-- being beside it as long as it lives ("summons"). See party.lua, which adds
-- to it in play, by the same tests. Nothing here is from encounter scripts.
return {
  [594] = { name = "Defias Henchman", how = "ran off" },   -- ran off 1 of the 8 times it was low
  [598] = { name = "Defias Miner", how = "ran off" },   -- ran off 2 of the 199 times it was low
  [622] = { name = "Goblin Engineer", how = "summoned" },   -- 3 of them seen to call
  [634] = { name = "Defias Overseer", how = "ran off" },   -- ran off 2 of the 60 times it was low
  [824] = { name = "Defias Digger", how = "ran off" },   -- ran off 3 of the 86 times it was low
  [1715] = { name = "Defias Insurgent", how = "ran off" },   -- ran off 1 of the 19 times it was low
  [1725] = { name = "Defias Watchman", how = "ran off" },   -- ran off 1 of the 28 times it was low
  [1726] = { name = "Defias Magician", how = "summoned" },   -- 1 of them seen to call
  [1727] = { name = "Defias Worker", how = "ran off" },   -- ran off 1 of the 51 times it was low
  [3638] = { name = "Devouring Ectoplasm", how = "summoned" },   -- in 2 lines of our leaders
  [3863] = { name = "Lupine Horror", how = "summoned" },   -- 10 of them seen to call
  [3947] = { name = "Goblin Shipbuilder", how = "ran off" },   -- ran off 1 of the 37 times it was low
  [4263] = { name = "Deepmoss Hatchling", how = "summoned" },   -- 1 of them seen to call
  [4286] = { name = "Scarlet Soldier", how = "ran off" },   -- ran off 3 of the 129 times it was low
  [4287] = { name = "Scarlet Gallant", how = "ran off" },   -- ran off 3 of the 147 times it was low
  [4289] = { name = "Scarlet Evoker", how = "ran off" },   -- ran off 1 of the 32 times it was low
  [4290] = { name = "Scarlet Guardsman", how = "ran off" },   -- ran off 4 of the 56 times it was low
  [4291] = { name = "Scarlet Diviner", how = "ran off" },   -- ran off 9 of the 107 times it was low
  [4292] = { name = "Scarlet Protector", how = "ran off" },   -- ran off 6 of the 88 times it was low
  [4298] = { name = "Scarlet Defender", how = "ran off" },   -- ran off 5 of the 114 times it was low
  [4299] = { name = "Scarlet Chaplain", how = "ran off" },   -- ran off 3 of the 60 times it was low
  [4301] = { name = "Scarlet Centurion", how = "ran off" },   -- ran off 1 of the 19 times it was low
  [4306] = { name = "Scarlet Torturer", how = "ran off" },   -- ran off 1 of the 36 times it was low
  [4436] = { name = "Razorfen Quilguard", how = "ran off" },   -- ran off 1 of the 28 times it was low
  [4438] = { name = "Razorfen Spearhide", how = "ran off" },   -- ran off 1 of the 8 times it was low
  [4442] = { name = "Razorfen Defender", how = "ran off" },   -- ran off 2 of the 64 times it was low
  [4515] = { name = "Death's Head Acolyte", how = "ran off" },   -- ran off 1 of the 8 times it was low
  [4518] = { name = "Death's Head Sage", how = "ran off" },   -- ran off 2 of the 28 times it was low
  [4519] = { name = "Death's Head Seer", how = "ran off" },   -- ran off 1 of the 7 times it was low
  [4520] = { name = "Razorfen Geomancer", how = "ran off" },   -- ran off 1 of the 10 times it was low
  [4523] = { name = "Razorfen Groundshaker", how = "ran off" },   -- ran off 1 of the 28 times it was low
  [4525] = { name = "Razorfen Earthbreaker", how = "ran off" },   -- ran off 1 of the 20 times it was low
  [4532] = { name = "Razorfen Beastmaster", how = "ran off" },   -- ran off 1 of the 12 times it was low
  [4540] = { name = "Scarlet Monk", how = "ran off" },   -- ran off 6 of the 122 times it was low
  [4623] = { name = "Quilguard Champion", how = "ran off" },   -- ran off 2 of the 68 times it was low
  [4805] = { name = "Blackfathom Sea Witch", how = "ran off" },   -- ran off 2 of the 67 times it was low
  [4807] = { name = "Blackfathom Myrmidon", how = "ran off" },   -- ran off 1 of the 57 times it was low
  [6206] = { name = "Caverndeep Burrower", how = "ran off" },   -- ran off 1 of the 10 times it was low
  [6427] = { name = "Haunting Phantasm", how = "summoned" },   -- 4 of them seen to call
  [7275] = { name = "Shadowpriest Sezz'ziz", how = "summons" },   -- 30 December 2026, the leaders' logs of four fives at Zul'Farrak's stair: from half a minute into the fight on two and more at once, every ten to twenty seconds, at 1874 1199 and 1895 1199, ten yards from where he stands, until he fell; none after
  [7849] = { name = "Mobile Alert System", how = "summons" },   -- 50 fights in the leaders' logs to 26 December 2026, others joined in 28 of them; a Mechanized Sentry and a Leprous Defender within five yards of it in the recording dg4a-gnomer-pk2
  [10411] = { name = "Eye of Naxxramas", how = "summoned" },   -- in 2 lines of our leaders
  [10419] = { name = "Crimson Conjuror", how = "summoned" },   -- in 15 lines of our leaders
  [17309] = { name = "Hellfire Watcher", how = "ran off" },   -- ran off 1 of the 18 times it was low
  [17395] = { name = "Shadowmoon Summoner", how = "summoned" },   -- 6 of them seen to call
  [17816] = { name = "Bogstrok", how = "ran off" },   -- ran off 1 of the 68 times it was low
  [18677] = { name = "Mekthorg the Wild", how = "ran off" },   -- ran off 1 of the 1 times it was low
}
